Voxel :: struct {
    material: u8; // 0 = empty voxel
}

Aux_Data :: struct {
    // tracks the last tick this voxel was updated. prevents double updates within the same tick.
    last_tick_updated: u16;
    // lifetime == 0 means infinite.
    lifetime: s16;

    // velocity
    vx: s8;
    vy: s8;
    vz: s8;
}

AIR :: Voxel.{material = 0};

operator == :: (a: Voxel, b: Voxel) -> bool {
    return a.material == b.material;
}

Material :: struct {
    color: [3] u8;
    metal: u8;
    emission: float;
}

Hit_Result :: struct {
    distance: float;
    normal: Vector3;
    uv: Vector2;
    voxel_pos: Vector3i;
}

encode :: (using material: Material) -> u64 {
    #import "Float16";
    // color:    RGB565
    // emission: f16;
    // metal:    unorm8
    packed: u64 = 0;
    packed |= (color[0].(u64) >> (8 - 5)) << 11;
    packed |= (color[1].(u64) >> (8 - 6)) << 5;
    packed |= (color[2].(u64) >> (8 - 5)) << 0;
    packed |= (cast(u64) float32_to_float16(emission)) << 16;
    packed |= metal << 32;
    return packed;
}

// 8x8x8 region of voxels
Brick :: struct {
    SIZE :: Brick_Indexer.SIZE;
    NUM_VOXELS :: Brick_Indexer.MAX_AREA;

    data: [NUM_VOXELS] Voxel;
}

Aux_Brick :: struct {
    SIZE :: Brick_Indexer.SIZE;
    NUM_VOXELS :: Brick_Indexer.MAX_AREA;

    data: [NUM_VOXELS] Aux_Data;
}

get_occupancy_mask :: (using brick: Brick, dest: [] u64) {
    ensure(dest.count == Brick.NUM_VOXELS / 64);

    index: u32 = 0;
    while index < NUM_VOXELS {
        dest[index / 64] = pack_bits_64(cast(*u8) *data[index]);
        index += 64;
    }
}

is_empty :: (using brick: Brick) -> bool {
    // #TODO: Perf. This could do something smarter.
    index: u32 = 0;
    while index < NUM_VOXELS {
        if pack_bits_64(cast(*u8) *data[index]) != 0 then return false;
        index += 64;
    }
    return true;
}

// 4x4x4 region of bricks
Sector :: struct {
    storage: Xar(Brick);
    brick_slots: [64] u8;

    aux_storage: Xar(Aux_Brick);
    aux_brick_slots: [64] u8;
}

get_allocation_mask :: (using sector: Sector) -> u64 {
    return pack_bits_64(brick_slots.data);
}

delete_empty_bricks :: (using sector: *Sector, mask: u64) -> u64 {
    empty_mask: u64 = 0;

    todo();

    return empty_mask;
}

get_brick_index_from_slot :: (alloc_mask: u64, slot_index: u32) -> u32 {
    start: u32 = 0;
    end: u32 = 64;

    while start < end {
        mid := (start + end) / 2;
        c: s32 = popcount(alloc_mask & ((1 << mid) - 1).(u64));
        if c.(u64) > slot_index {
            end = mid;
        } else {
            start = mid + 1;
        }
    }
    return end - 1;
}


Voxel_Volume :: struct {
    sectors: Table(u32, Sector);
    dirty_locations: Table(u32, u64);

    arena: *Arena;

    palette: [256] Material;

    // GPU Resources:
    storage: *RHIBuffer;
    occupancy: *RHIBuffer;

    sector_allocator: Brick_Slot_Allocator;

    gpu_palette: Gpu_Material_Palette;

    // #TODO: remove
    //  This is here because we don't support having voxels in negative coords
    //  So to center something on an entity position we need a local offset on the volume itself.
    //  It would probably just be better to have child entities?
    relative_transform: Vector3;
}

init_arena :: (volume: *Voxel_Volume) {
    volume.arena = make_arena("Voxel Volume");
    volume.sectors.allocator = arena_allocator(volume.arena);
    volume.dirty_locations.allocator = arena_allocator(volume.arena);
}

get_sector :: (volume: *Voxel_Volume, sector_index: u32, create := false, mark_as_dirty : u64 = 0) -> *Sector {
    sector := table_find_pointer(*volume.sectors, sector_index);
    if !sector && create {
        if !volume.arena {
            init_arena(volume);
        }
        sector = table_add(*volume.sectors, sector_index, .{});
        sector.storage.allocator = arena_allocator(volume.arena);
        sector.aux_storage.allocator = arena_allocator(volume.arena);
    }

    if mark_as_dirty {
        dirty_locs := find_or_add(*volume.dirty_locations, sector_index);
        dirty_locs.* |= mark_as_dirty;
    }

    return sector;
}

get_sector :: (volume: *Voxel_Volume, pos: Vector3i, create := false, mark_as_dirty : u64 = 0) -> *Sector {
    if !World_Sector_Indexer.in_bounds(pos) return null;

    sector_index: u32 = World_Sector_Indexer.get_index(pos);
    return get_sector(volume, sector_index, create, mark_as_dirty);
}

get_brick :: (volume: *Voxel_Volume, pos: Vector3i, create := false, mark_as_dirty := false) -> *Brick {
    brick_index := Mask_Indexer.get_index(pos);
    dirty_mask: u64 = ifx mark_as_dirty then (cast(u64)1) << brick_index else 0;

    sector := get_sector(volume, pos >> Mask_Indexer.SHIFT, create, dirty_mask);

    if !sector then return null;

    return get_brick(sector, brick_index, create);
}

get_brick :: (using sector: *Sector, index: u32, create: bool = false) -> *Brick {
    slot := brick_slots[index];
    if slot != 0 {
        return *storage[slot - 1];
    }
    if create {
        slot = cast(u8) (storage.count + 1);
        brick_slots[index] = slot;
        return xar_add(*storage);
    }
    return null;
}

get_aux_brick :: (volume: *Voxel_Volume, pos: Vector3i, create := false, mark_as_dirty := false) -> *Aux_Brick {
    brick_index := Mask_Indexer.get_index(pos);
    dirty_mask: u64 = ifx mark_as_dirty then (cast(u64)1) << brick_index else 0;

    sector := get_sector(volume, pos >> Mask_Indexer.SHIFT, create, dirty_mask);

    if !sector then return null;

    return get_aux_brick(sector, brick_index, create);
}

get_aux_brick :: (using sector: *Sector, index: u32, create: bool = false) -> *Aux_Brick {
    slot := aux_brick_slots[index];
    if slot != 0 {
        return *aux_storage[slot - 1];
    }
    if create {
        slot = cast(u8) (aux_storage.count + 1);
        aux_brick_slots[index] = slot;
        return xar_add(*aux_storage);
    }
    return null;
}

set_voxel :: (using volume: *Voxel_Volume, pos: Vector3i, voxel: Voxel) {
    brick := get_brick(volume, pos >> Brick_Indexer.SHIFT, true, true);

    if brick == null then return; // out of bounds;
    index := Brick_Indexer.get_index(pos);
    brick.data[index] = voxel;
}

set_aux_data :: (using volume: *Voxel_Volume, pos: Vector3i, aux_data: Aux_Data) {
    brick := get_aux_brick(volume, pos >> Brick_Indexer.SHIFT, true, true);

    if brick == null then return; // out of bounds;
    index := Brick_Indexer.get_index(pos);
    brick.data[index] = aux_data;
}

get_voxel :: (using volume: *Voxel_Volume, pos: Vector3i) -> Voxel {
    brick := get_brick(volume, pos >> Brick_Indexer.SHIFT, false, false);
    return ifx brick then brick.data[Brick_Indexer.get_index(pos)] else .{};
}

get_voxel_ptr :: (using volume: *Voxel_Volume, pos: Vector3i) -> *Voxel {
    brick := get_brick(volume, pos >> Brick_Indexer.SHIFT, false, false);
    return ifx brick then *brick.data[Brick_Indexer.get_index(pos)] else null;
}

is_empty :: (vox: Voxel) -> bool {
    return vox.material == 0;
}

mark_all_dirty :: (using volume: *Voxel_Volume) {
    for sector, index : sectors {
        table_set(*dirty_locations, index, get_allocation_mask(sector));
    }
}

copy_volume :: (using volume: *Voxel_Volume, source: Voxel_Volume) {
    for * source.sectors {
        source_sector := it;
        source_sector_index := it_index;

        target_sector := get_sector(volume, World_Sector_Indexer.get_pos(source_sector_index), create = true);

        for source_brick_index : Bit_Iter.{get_allocation_mask(source_sector)} {
            source_brick := get_brick(source_sector, source_brick_index);
            target_brick := get_brick(target_sector, source_brick_index, create = true);
            memcpy(target_brick.data.data, source_brick.data.data, size_of(Voxel) * Brick.NUM_VOXELS);
        }
    }
    memcpy(*volume.palette, *source.palette, size_of(Material) * volume.palette.count);
    mark_all_dirty(volume);
}

traverse_region_simd :: (volume: *Voxel_Volume, region: AABB, $body: Code, create_empty := false, filter: Code = #code get_allocation_mask(sector)) #expand {
    min := floor(region.min) >> (Brick_Indexer.SHIFT + Mask_Indexer.SHIFT);
    max := ceil(region.max) >> (Brick_Indexer.SHIFT + Mask_Indexer.SHIFT);

    for x: min.x..max.x-1 { for y: min.y..max.y-1 { for z: min.z..max.z-1 {
        sector_index: u32 = cast(u32) World_Sector_Indexer.get_index(x, y, z);
        sector_pos := SECTOR_SIZE * World_Sector_Indexer.get_pos(sector_index);

        sector := get_sector(volume, World_Sector_Indexer.get_pos(sector_index), create = create_empty);
        if !sector {
            continue;
        }

        sector_mask: u64 = 0;
        #insert,scope() filter;
        dirty_mask: u64 = 0;

        for brick_index : Bit_Iter.{sector_mask} {
            brick := get_brick(sector, brick_index, create = create_empty);
            if !brick then continue;

            brick_pos := sector_pos + Mask_Indexer.get_pos(brick_index) * Brick_Indexer.SIZE;

            dirty := false;
            for index : 0..((Brick.NUM_VOXELS / 16) - 1) {
                base_index := index * 16;
                data := brick.data.data;

                change_mask: s16;

                #asm AVX,AVX2 {
                    movdqu voxels:, [data + base_index];
                    movdqu old_voxels:, voxels;
                }

                #insert,scope() body;

                #asm AVX,AVX2 {
                    movdqu [data + base_index], voxels;
                    pcmpeqb changed:, voxels, old_voxels;
                    pmovmskb change_mask, changed;
                }

                if change_mask != 0xFFFF {
                    dirty = true;
                }
            }
            dirty_mask |= ((cast(u64)dirty) << brick_index.(u64));
        }

        sector_dirty_mask := table_find_pointer(*volume.dirty_locations, sector_index,, arena_allocator(volume.arena));
        if !sector_dirty_mask {
            sector_dirty_mask = table_add(*volume.dirty_locations, sector_index, dirty_mask,, arena_allocator(volume.arena));
        }
        sector_dirty_mask.* = dirty_mask;
    }}}
}

traverse_region :: (volume: *Voxel_Volume, region: AABB, $body: Code, create_empty := false, filter: Code = #code get_allocation_mask(sector)) #expand {
    min := floor(region.min) >> (Brick_Indexer.SHIFT + Mask_Indexer.SHIFT);
    max := ceil(region.max) >> (Brick_Indexer.SHIFT + Mask_Indexer.SHIFT);

    for x: min.x..max.x-1 { for y: min.y..max.y-1 { for z: min.z..max.z-1 {
        sector_index: u32 = cast(u32) World_Sector_Indexer.get_index(x, y, z);

        sector := get_sector(volume, World_Sector_Indexer.get_pos(sector_index), create = create_empty);
        if !sector {
            continue;
        }

        sector_pos := SECTOR_SIZE * World_Sector_Indexer.get_pos(sector_index);
        sector_mask: u64 = 0;
        #insert,scope() filter;
        dirty_mask: u64 = 0;

        for brick_index : Bit_Iter.{sector_mask} {
            brick := get_brick(sector, brick_index, create = create_empty);
            if !brick then continue;

            brick_pos := sector_pos + Mask_Indexer.get_pos(brick_index) * Brick_Indexer.SIZE;

            dirty := false;
            for * voxel, voxel_index : brick.data {
                old_voxel := voxel.*;
                #insert,scope() body;

                if old_voxel != voxel.* {
                    dirty = true;
                }
            }
            dirty_mask |= ((cast(u64)dirty) << brick_index.(u64));
        }

        sector_dirty_mask := table_find_pointer(*volume.dirty_locations, sector_index,, arena_allocator(volume.arena));
        if !sector_dirty_mask {
            sector_dirty_mask = table_add(*volume.dirty_locations, sector_index, dirty_mask,, arena_allocator(volume.arena));
        }
        sector_dirty_mask.* = dirty_mask;
    }}}
}

get_local_bounds :: (volume: Voxel_Volume) -> AABB {
    result: AABB;
    for * volume.sectors {
        sector := it;
        sector_index := it_index;

        sector_pos := SECTOR_SIZE * World_Sector_Indexer.get_pos(sector_index);

        sector_alloc_mask := get_allocation_mask(sector);
        // fast path for entirely full or empty sectors:
        if sector_alloc_mask == ~0 {
            sector_bounds := AABB.{make_vector3(sector_pos), make_vector3(sector_pos + SECTOR_SIZE)};
            result += sector_bounds;
            continue;
        } else if sector_alloc_mask == 0 {
            continue;
        }

        for brick_index : Bit_Iter.{get_allocation_mask(sector)} {
            brick := get_brick(sector, brick_index);

            brick_pos := sector_pos + Mask_Indexer.get_pos(brick_index) * Brick_Indexer.SIZE;

            occ_mask: [Brick.NUM_VOXELS / 64] u64;
            get_occupancy_mask(brick, occ_mask);
            for mask, occ_index : occ_mask {
                for mask_index : Bit_Iter.{mask} {
                    voxel_index := occ_index * 64 + mask_index; // 64 = 64 bits

                    pos := make_vector3(brick_pos + Brick_Indexer.get_pos(voxel_index)) + volume.relative_transform;
                    voxel_box := make_aabb(pos + make_vector3(0.5), make_vector3(1));

                    result += voxel_box;
                }
            }
        }
    }

    return result;
}

get_coarse_bounds :: (using volume: Voxel_Volume) -> AABB {
    result: AABB;
    for sectors {
        sector := it;
        sector_index := it_index;

        sector_pos := make_vector3(SECTOR_SIZE * World_Sector_Indexer.get_pos(sector_index)) + volume.relative_transform;
        result += make_aabb(sector_pos + make_vector3(SECTOR_SIZE) / 2., make_vector3(SECTOR_SIZE));
    }
    return result;
}

get_step_level :: (using volume: *Voxel_Volume, pos: Vector3i) -> s32 {
    k: s32 = Mask_Indexer.ShiftH + Brick_Indexer.ShiftH;

    sector := table_find_pointer(*sectors, World_Sector_Indexer.get_index(pos >> k));
    if !sector {
        return k;
    }

    k = Brick_Indexer.ShiftH;

    brick := get_brick(sector, Mask_Indexer.get_index(pos >> k));

    if !brick {
        return k;
    }

    vox := brick.data[Brick_Indexer.get_index(pos)];

    return (ifx is_empty(vox) then 0 else -1).(s32);
}

ray_cast :: (using volume: *Voxel_Volume, world_start: Vector3, dir: Vector3, max_steps: u32 = 512) -> Hit_Result {
    start := world_start + volume.relative_transform;

    inv_dir := 1. / dir;
    a := step(make_vector3(0.), dir);
    t_start := (step(make_vector3(0.), dir) - start) * inv_dir;
    pos := floor(start);

    for 0..max_steps-1 {
        side_dist := t_start + make_vector3(pos) * inv_dir;
        t_min := min(min(side_dist.x, side_dist.y), side_dist.z) + 0.0001;
        ray_pos := start + t_min * dir;
        pos = make_vector3i(ray_pos);

        k := get_step_level(volume, pos);

        if k < 0 {
            side_mask := step(make_vector3(t_min), side_dist);

            hit: Hit_Result = ---;
            hit.distance = t_min;
            hit.voxel_pos = pos;
            hit.normal = lerp(.{0, 0, 0}, -(sign(dir)), side_mask);
            hit.uv = frac(lerp(Vector2.{ray_pos.forward, ray_pos.left}, make_vector2(ray_pos.up), Vector2.{side_mask.forward, side_mask.left}));

            return hit;
        }
        m: s32 = ((1).(s32) << k) - 1;
        pos.x = ifx dir.x < 0 then (pos.x & ~m) else (pos.x | m);
        pos.y = ifx dir.y < 0 then (pos.y & ~m) else (pos.y | m);
        pos.z = ifx dir.z < 0 then (pos.z & ~m) else (pos.z | m);
    }

    return .{};
}

as_gpu :: (using volume: *Voxel_Volume, transform: Matrix4) -> Gpu_Voxel_Volume {
    success, inv_transform := inverse(transform);
    return .{ storage.device_address, occupancy.device_address, gpu_palette.buffer.device_address, transform, inv_transform};
}

destroy_resources :: (using volume: *Voxel_Volume) {
    if volume.arena {
        rhi_buffer_unmap(gpu_palette.buffer);
        rhi_buffer_destroy(gpu_palette.buffer);
        rhi_buffer_destroy(storage);
        rhi_buffer_destroy(occupancy);
    }
}

World_Sector_Indexer :: Linear_Indexer(12, 8, true);
Mask_Indexer :: Linear_Indexer(2, 2, false); // 4 x 4 x 4 (64 bit mask)
Brick_Indexer :: Linear_Indexer(3, 3, false);

#load "utils.jai";
