SECTOR_SIZE :: #run Mask_Indexer.SIZE * Brick_Indexer.SIZE;
VIEW_SIZE :: #run Vector2u.{4096, 2048} / Vector2u.{xx SECTOR_SIZE.x, xx SECTOR_SIZE.y};
NUM_VIEW_SECTORS :: #run VIEW_SIZE.x * VIEW_SIZE.x * VIEW_SIZE.y;

Gpu_Voxel_Storage :: struct {
    base_slots: [NUM_VIEW_SECTORS] u32;
    brick_masks: [NUM_VIEW_SECTORS] u64;
    sector_masks: [NUM_VIEW_SECTORS / 64] u64;
    brick_voxel_data: [] u8;
}

Gpu_Voxel_Volume :: struct {
    storage: Gpu_Ptr;
    occupancy: Gpu_Ptr;
    palette: Gpu_Ptr;

    transform: Matrix4;
    inv_transform: Matrix4;
}

Gpu_Sector_Update :: struct {
    sector_index: u32;
    alloc_info: u32;
    alloc_mask: u64;
    dirty_mask: u64;
    source_data: Gpu_Ptr;
}

Gpu_Material_Palette :: struct {
    gpu_ptr: Gpu_Ptr;
    mapped: *u64;
    // cache of the material data in cpu memory to avoid expensive gpu memory reads.
    cached: [256] u64;
}

voxel_update_pipeline: Gpu_Pipeline;

Sector_Alloc_Info :: struct {
    PAGE_SIZE :: 16;

    // base_page: 28;
    // level_of_detail: 2;
    // requested_flag: 1;
    bitfield: u32;
    alloc_mask: u64;
}

get_packed_header :: (using sector_alloc_info: Sector_Alloc_Info) -> u32 {
    if alloc_mask == 0 then return 0;

    return (get_base_page(sector_alloc_info) << 4) | (get_level_of_detail(sector_alloc_info) << 2) | ((cast(u32)get_requested_flag(sector_alloc_info)) << 0);
}

get_base_page :: (using sector_alloc_info: Sector_Alloc_Info) -> u32 {
    return get_bitfield(bitfield, 0, 28);
}
set_base_page :: (using sector_alloc_info: *Sector_Alloc_Info, val: u32) {
    set_bitfield(*bitfield, val, 0, 28);
}

get_level_of_detail :: (using sector_alloc_info: Sector_Alloc_Info) -> u32 {
    return get_bitfield(bitfield, 28, 2);
}
set_level_of_detail :: (using sector_alloc_info: *Sector_Alloc_Info, val: u32) {
    set_bitfield(*bitfield, val, 28, 2);
}

get_requested_flag :: (using sector_alloc_info: Sector_Alloc_Info) -> bool {
    return xx get_bitfield(bitfield, 30, 1);
}

set_requested_flag :: (using sector_alloc_info: *Sector_Alloc_Info, val: bool) {
    set_bitfield(*bitfield, xx val, 30, 1);
}

get_data_size :: (using sector_alloc_info: Sector_Alloc_Info) -> u64 {
    num_allocs := cast(u64) popcount(alloc_mask);
    lod := get_level_of_detail(sector_alloc_info);
    return num_allocs * get_brick_stride(lod);
}

get_brick_stride :: (lod: u32) -> u32 {
    return cast(u32) size_of(Brick) >> (lod * 3);
}

get_base_address :: (using sector_alloc_info: Sector_Alloc_Info) -> u64 {
    return get_base_page(sector_alloc_info) * Sector_Alloc_Info.PAGE_SIZE;
}

init_voxel_update_pipeline :: () {
    success, compute_spv := compile_shader("assets/shaders/source/voxel_update_cs.slang");
    assert(success);
    voxel_update_pipeline = gpu_create_compute_pipeline(compute_spv);
}

destroy_voxel_update_pipeline :: () {
    gpu_free_pipeline(voxel_update_pipeline);
}

sync_voxel_data :: (cmd_buff: Gpu_Command_Buffer, view_data: *RenderViewData, volume: *Voxel_Volume) -> bool {
    if !volume.arena then return false;

    storage_size : s64 : 1024 * 1024 * 200;  // 200MB for now.
    if volume.storage == 0 {
        #assert(size_of(Material) == size_of(u64));

        _, volume.storage = gpu_malloc(storage_size, .GPU);
        _, volume.occupancy = gpu_malloc(storage_size / 8, .GPU);
        volume.gpu_palette.mapped, volume.gpu_palette.gpu_ptr = gpu_malloc(256 * size_of(u64));

        init(*volume.sector_allocator, VIEW_SIZE, volume.arena);
    }

    // Update material palette:
    {
        palette := *volume.gpu_palette;
        for volume.palette {
            encoded := encode(it);
            if palette.cached[it_index] != encoded {
                palette.mapped[it_index] = encoded;
                palette.cached[it_index] = encoded;
            }
        }
    }


    MAX_UPDATE_DATA_SIZE :: 1024 * 1024 * 64;
    MAX_UPDATE_SECTORS :: 32768;

    Update :: struct {
        sector_index: u32;
        dirty_mask: u64;
    }
    batch: [..] Update;
    batch.allocator = arena_allocator(frame_arena());

    sector_allocator := *volume.sector_allocator;

    update_size: u64 = 0;
    max_address: u64 = 0;

    for volume.dirty_locations {
        defer remove it;
        dirty_mask := it;
        sector_index := it_index;

        sector_pos: Vector3i = World_Sector_Indexer.get_pos(sector_index);
        sector_alloc := get_sector(sector_allocator, sector_pos);

        if !sector_alloc then continue;

        if table_contains(*volume.sectors, sector_index) {
            sector: *Sector = table_find_pointer(*volume.sectors, sector_index);
            alloc_mask: u64 = get_allocation_mask(sector);
            lod := get_sector_lod(sector_pos);

            reserve(sector_allocator, sector_alloc, alloc_mask, lod);
        } else {
            reserve(sector_allocator, sector_alloc, 0, 0);
            dirty_mask = 0;
        }

        if dirty_mask != 0 {
            data_size := get_data_size(sector_alloc);
            update_size += data_size;
            max_address = max(max_address, get_base_address(sector_alloc) + data_size);
        }
        
        array_add(*batch, .{ sector_index, dirty_mask });
        update_size += size_of(Gpu_Sector_Update);

        if batch.count >= MAX_UPDATE_SECTORS || update_size >= MAX_UPDATE_DATA_SIZE then break;
    }

    if batch.count == 0 then return false;

    ensure(max_address.(s64) <= storage_size);

    staging_cpu, staging_gpu := gpu_malloc(update_size.(s64));
    gpu_enqueue_destroy(cmd_buff, staging_gpu);

    update_records := cast(*Gpu_Sector_Update) staging_cpu;
    update_data := cast(*u8)(update_records + batch.count);
    ensure(update_data.(u64) % 16 == 0); // ensure 16 byte alignment

    for update : batch {
        sector_index := update.sector_index;
        dirty_mask := update.dirty_mask;
        sector_pos := World_Sector_Indexer.get_pos(sector_index);
        sector_alloc := get_sector(*volume.sector_allocator, sector_pos);

        data_offset := (update_data.(u64)) - (staging_cpu.(u64));
        update_records.* = .{
            sector_index = get_linear_index(.{xx sector_pos.x, xx sector_pos.y, xx sector_pos.z }, VIEW_SIZE.x, VIEW_SIZE.y),
            alloc_info = get_packed_header(sector_alloc),
            alloc_mask = sector_alloc.alloc_mask,
            dirty_mask = dirty_mask,
            source_data = staging_gpu + data_offset.(Gpu_Ptr),
        };
        update_records += 1;
    
        if sector_alloc.alloc_mask != 0 {
            sector := table_find_pointer(*volume.sectors, sector_index);
            ensure(sector != null, "Null sector");
            update_mask := sector_alloc.alloc_mask;

            for brick_index : Bit_Iter.{update_mask} {
                brick := get_brick(sector, brick_index);
                ensure(brick != null, "Null brick idx: % (mask: %)", brick_index, update_mask);

                ensure(get_level_of_detail(sector_alloc) == 0);
                brick_size := get_brick_stride(get_level_of_detail(sector_alloc));
                memcpy(update_data, brick.data.data, brick_size);
                update_data += brick_size;
            }
        }
    }

    params_cpu, params_gpu := gpu_arena_alloc(view_data.constant_buffer_allocator, Voxel_Update_Params);
    params_cpu.num_records = xx batch.count;
    params_cpu.update_record_buffer = staging_gpu;
    params_cpu.volume = as_gpu(volume, .{});

    gpu_set_pipeline(cmd_buff, voxel_update_pipeline);
    gpu_dispatch(cmd_buff, params_gpu, .[(batch.count.(u32) + 63) / 64, 1, 1]);

    return true;
}

get_sector_lod :: (pos: Vector3i) -> u32 {
    // #TODO
    return 0;
}

#scope_file

Voxel_Update_Params :: struct {
    num_records: u32;
    update_record_buffer: Gpu_Ptr;

    volume: Gpu_Voxel_Volume;
}

#load "brick_allocator.jai";