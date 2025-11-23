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
    storage: VkDeviceAddress;
    occupancy: VkDeviceAddress;
    palette: VkDeviceAddress;

    transform: Matrix4;
    inv_transform: Matrix4;
}

Gpu_Sector_Update :: struct {
    sector_index: u32;
    alloc_info: u32;
    alloc_mask: u64;
    dirty_mask: u64;
    source_data: VkDeviceAddress;
}

Gpu_Material_Palette :: struct {
    buffer: *RHIBuffer;
    mapped: *u64;
    // cache of the material data in cpu memory to avoid expensive gpu memory reads.
    cached: [256] u64;
}

voxel_update_pipeline: RHIComputePipeline;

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

init_voxel_update_pipeline :: (file: string, bindless_set_layout: *RHIDescriptorSetLayout, offset_layout: *RHIDescriptorSetLayout) -> *RHIPipeline {
    used_bindless_bindings := RHIDescriptorSetLayoutBinding.[
    ];

    layout_decls := RHIDescriptorSetLayoutDecl.[
        .{bindless_set_layout, used_bindless_bindings},
    ];

    pipeline_create_info: RHIComputePipelineCreateInfo;
    rhi_set_compute_shader(*pipeline_create_info, file);
    rhi_set_pipeline_layout_desc(*pipeline_create_info, layout_decls, size_of(Voxel_Update_PushConsts), .COMPUTE_BIT, .[], 0);

    voxel_update_pipeline = rhi_compute_pipeline_build(pipeline_create_info);
    return *voxel_update_pipeline;
}

destroy_voxel_update_pipeline :: () {
    rhi_compute_pipeline_destroy(voxel_update_pipeline);
}

sync_voxel_data :: (rg: *RenderGraph, view_data: *RenderViewData, volume: *Voxel_Volume) -> bool {
    if !volume.arena then return false;

    if volume.storage == null {
        storage_size : u64 : 1024 * 1024 * 200;  // 500MB for now.

        storage_buffer_info := RHIBufferCreateInfo.{
            size = storage_size,
            usage_flags = .TRANSFER_DST_BIT | .RW_STRUCTURED_BUFFER_BIT | .SHADER_DEVICE_ADDRESS_BIT,
        }; 

        occupancy_buffer_info := RHIBufferCreateInfo.{
            size = storage_size / 8,
            usage_flags = .RW_STRUCTURED_BUFFER_BIT | .SHADER_DEVICE_ADDRESS_BIT,
        };

        assert(size_of(Material) == size_of(u64));
        palette_buffer_info := RHIBufferCreateInfo.{
            size = size_of(u64) * 256,
            usage_flags = .RW_STRUCTURED_BUFFER_BIT | .SHADER_DEVICE_ADDRESS_BIT,
        };

        volume.storage = rhi_buffer_create(storage_buffer_info, .DEVICE_LOCAL_BIT, 0, false, volume.arena);
        volume.occupancy = rhi_buffer_create(occupancy_buffer_info, .DEVICE_LOCAL_BIT, 0, false, volume.arena);
        volume.gpu_palette.buffer = rhi_buffer_create(palette_buffer_info, .DEVICE_LOCAL_BIT | .HOST_VISIBLE_BIT, 0, false, volume.arena);
        // keep the buffer mapped for now. #TODO: is this necessary?
        volume.gpu_palette.mapped = rhi_buffer_map(volume.gpu_palette.buffer);
        rhi_debug_set_object_name(volume.storage, "Voxel Storage");
        rhi_debug_set_object_name(volume.occupancy, "Voxel Occupancy");

        init(*volume.sector_allocator, VIEW_SIZE, volume.arena);
    }

    // Update material palette:
    {
        palette := *volume.gpu_palette;
        needs_flush := false;
        for volume.palette {
            encoded := encode(it);
            if palette.cached[it_index] != encoded {
                palette.mapped[it_index] = encoded;
                palette.cached[it_index] = encoded;
                needs_flush = true;
            }
        }
        if needs_flush {
            rhi_buffer_flush(palette.buffer);
        }
    }


    MAX_UPDATE_DATA_SIZE :: 1024 * 1024 * 64;
    MAX_UPDATE_SECTORS :: 32768;

    Update :: struct {
        sector_index: u32;
        dirty_mask: u64;
    }
    batch: [..] Update;
    batch.allocator = arena_allocator(rdg_frame_arena(rg));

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

    ensure(max_address <= volume.storage.desc.size);

    Pass_Data :: struct {
        batch: [..] Update;
        update_size: u64;
        volume: *Voxel_Volume;
        staging_buffer_view: RDGResourceViewHandle;
        view_data: *RenderViewData;
    }

    pass_data := rdg_allocate_pass_data(rg, Pass_Data);
    pass_data.batch = batch;
    pass_data.update_size = update_size;
    pass_data.view_data = view_data;
    pass_data.volume = volume;

    staging_buffer_desc := RDGBufferDescription.{
        debug_name = "Voxel Update Staging Buffer",
        size = update_size,
        usage = .TRANSFER_SRC_BIT | .SHADER_DEVICE_ADDRESS_BIT,
        host_visible = true,
    };
    staging_buffer := rdg_create_buffer(rg, staging_buffer_desc);
    pass_data.staging_buffer_view = rdg_create_buffer_view(rg, staging_buffer, "Voxel Update Staging Buffer View");


    usage_descs := RDGResourceUsageDesc.[
        .{ view_handle = pass_data.staging_buffer_view, state_and_stage = .{.READ_TRANSFER, .TRANSFER_BIT }},
    ];

    rdg_add_pass(rg, "Upload Voxel Data", .GRAPHICS, usage_descs, pass_data, (cmd_list: *RHICmdList, pass_data_ptr: *void) {
        pass_data := cast(*Pass_Data)pass_data_ptr;

        staging_buffer := rdg_get_buffer(pass_data.staging_buffer_view);

        mapped := cast(*Gpu_Sector_Update) rhi_buffer_map(staging_buffer);
        update_records := mapped;
        update_data := cast(*u8)(update_records + pass_data.batch.count);
        ensure(update_data.(u64) % 16 == 0);

        for update : pass_data.batch {
            sector_index := update.sector_index;
            dirty_mask := update.dirty_mask;
            sector_pos := World_Sector_Indexer.get_pos(sector_index);
            sector_alloc := get_sector(*pass_data.volume.sector_allocator, sector_pos);

            data_offset := (update_data.(u64)) - (mapped.(u64));
            update_records.* = .{
                sector_index = get_linear_index(.{xx sector_pos.x, xx sector_pos.y, xx sector_pos.z }, VIEW_SIZE.x, VIEW_SIZE.y),
                alloc_info = get_packed_header(sector_alloc),
                alloc_mask = sector_alloc.alloc_mask,
                dirty_mask = dirty_mask,
                source_data = staging_buffer.device_address + data_offset,
            };
            update_records += 1;
        
            if sector_alloc.alloc_mask != 0 {
                sector := table_find_pointer(*pass_data.volume.sectors, sector_index);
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

        rhi_buffer_unmap(staging_buffer);

        rhi_buffer_flush(staging_buffer);

        push_consts: Voxel_Update_PushConsts;
        push_consts.num_records = xx pass_data.batch.count;
        push_consts.update_record_buffer = staging_buffer.device_address;
        push_consts.volume = as_gpu(pass_data.volume, .{});

        rhi_cmd_bind_pipeline(cmd_list,  voxel_update_pipeline);

        rhi_cmd_bind_descriptor_sets(cmd_list, voxel_update_pipeline, 0, .[pass_data.view_data.bindless_set], .[]);

        rhi_cmd_push_constants(cmd_list, voxel_update_pipeline, .COMPUTE_BIT, 0, size_of(Voxel_Update_PushConsts), *push_consts);

        rhi_cmd_dispatch(cmd_list, cast(u32) (pass_data.batch.count + 63) / 64, 1, 1);
    });

    return true;
}

get_sector_lod :: (pos: Vector3i) -> u32 {
    // #TODO
    return 0;
}

#scope_file

Voxel_Update_PushConsts :: struct {
    num_records: u32;
    update_record_buffer: VkDeviceAddress;

    volume: Gpu_Voxel_Volume;
}

#load "brick_allocator.jai";
