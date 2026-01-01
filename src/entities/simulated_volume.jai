Simulated_Material :: enum u8 {
    SAND :: 121;
}

Simulated_Volume :: struct {
    using #as base: Voxel_Volume;
    active_bricks: Table(u32, u64);
}

// Copy the dirty locations into the list of active sectors.
// any dirty sectors should contain the list of all voxels which were moved this tick
// and therefore cannot be totally stable.
// This is kind of crude, since it's not actually testing if the changed voxels are physically simulated but at worst we will
// update each sector 1 time and it will stabilize. The alternative is adding hooks in a bunch of really ugly places so this
// might just be good enough for now.
update_dirty_bricks :: (world: *World) {
    for each_entity_with(world, Simulated_Volume) {
        volume := it._Simulated_Volume;
        for dirty_mask, sector_index : it._Simulated_Volume.dirty_locations {
            mask := find_or_add(*volume.active_bricks, sector_index,, arena_allocator(volume.arena));
            mask.* |= dirty_mask;
        }
    }
}

simulation_init :: () {
    num_cpus := get_number_of_processors();
    assert(num_cpus >= 1);
    if num_cpus > 128 then num_cpus = 128;
    // Only use N-1 threads to allow the main thread to process work.
    num_threads := max(num_cpus - 1, 1);

    init(*sim_thread_group, num_threads, sim_proc, enable_work_stealing = true,, global_allocator /* #todo */);
    sim_thread_group.logging = false;

    start(*sim_thread_group);
}


StepSim :: (world: *World, state: Key_Current_State) {
    if test_flag_bit(state, .START) {
        step_sim = true;
    }
} @RegisterInputAction

enable_sim_stepping := false;
step_sim := false;
execute_voxel_simulation :: (world: *World) {
    work_buckets: [8] Xar(Sim_Work_Unit);

    if enable_sim_stepping && !step_sim then return;
    defer step_sim = false;

    {
        ZoneScoped("Collect work units");
        for each_entity(world, Simulated_Voxel_Entity) {
            volume := *it.volume;
            for dirty_mask, sector_index : it.volume.active_bricks {
                sector := get_sector(it.volume, sector_index);

                sector_pos := Mask_Indexer.SIZE * World_Sector_Indexer.get_pos(sector_index);

                for brick_index : Bit_Iter.{dirty_mask} {
                    brick := get_brick(sector, brick_index);

                    if is_empty(brick) then continue;

                    brick_local_pos := Mask_Indexer.get_pos(brick_index);
                    brick_pos := sector_pos + brick_local_pos;

                    bucket_index := (brick_pos.x & 1) | ((brick_pos.y & 1) << 1) | ((brick_pos.z & 1) << 2);

                    work := xar_add(*work_buckets[bucket_index],, frame_allocator());
                    work.volume = volume;

                    for n_z : s32.[-1, 0, 1] {
                    for n_y : s32.[-1, 0, 1] {
                    for n_x : s32.[-1, 0, 1] {
                        offset_vec := Vector3i.{n_x, n_y, n_z};
                        brick_offset := (brick_local_pos + offset_vec) >> 2;
                        neighbour_index := get_neighbour_index(n_x, n_y, n_z);

                        // Reuse the current sector if the neighbour brick is within the current sector.
                        if brick_offset.x != 0 || brick_offset.y != 0 || brick_offset.z != 0 {
                            // #todo: for now, all bricks containing simulated voxels must have populated adjacent bricks.
                            neighbour_pos := brick_pos + offset_vec;
                            neighbour := get_brick(volume, neighbour_pos, create = true);
                            work.aux_bricks[neighbour_index] = get_aux_brick(volume, neighbour_pos, create = true);
                            work.bricks[neighbour_index] = neighbour;
                            work.brick_indices[neighbour_index] = Mask_Indexer.get_index(neighbour_pos);
                            work.sector_indices[neighbour_index] = World_Sector_Indexer.get_index(neighbour_pos >> Mask_Indexer.SHIFT);
                        } else {
                            neighbour_brick_index := Mask_Indexer.get_index(brick_local_pos + offset_vec);
                            neighbour := get_brick(sector, neighbour_brick_index, create = true);
                            work.bricks[neighbour_index] = neighbour;
                            work.aux_bricks[neighbour_index] = get_aux_brick(sector, neighbour_brick_index, create = true);
                            work.brick_indices[neighbour_index] = neighbour_brick_index;
                            work.sector_indices[neighbour_index] = sector_index;
                        }
                    }}}
                }
            }

            table_reset(*it.volume.active_bricks);
        }
    }

    for step_index : 0..7 {
        for * work : work_buckets[step_index] {
            add_work(*sim_thread_group, work);
        }

        remaining := work_buckets[step_index].count;
        while remaining > 0 {
            results := get_completed_work(*sim_thread_group);
            for results {
                remaining -= 1;

                result := cast(*Sim_Work_Unit) it;

                for brick_index : 0..result.dirty.count-1 {
                    if result.bricks[brick_index] == null then continue;

                    dirty := result.dirty[brick_index];
                    if dirty {
                        // dirty the render state of the bricks that have direct changes:
                        dirty_mask := ((cast(u64) 1) << result.brick_indices[brick_index].(u64));
                        sector_dirty_mask := find_or_add(*result.volume.dirty_locations, result.sector_indices[brick_index],, arena_allocator(result.volume.arena));
                        sector_dirty_mask.* |= dirty_mask;

                        // dirty the simulation state for any bricks neighbouring changed bricks
                        neighbours := NEIGHBOURS_LUT[brick_index];
                        for neighbour_index : neighbours {
                            if neighbour_index == 0 || result.bricks[neighbour_index] == null then break;

                            sector_dirty_mask := find_or_add(*result.volume.active_bricks, result.sector_indices[neighbour_index],, arena_allocator(result.volume.arena));
                            sector_dirty_mask.* |= ((cast(u64) 1) << result.brick_indices[neighbour_index]);
                        }
                    }
                }
            }
        }
    }
}

simulation_shutdown :: () {
    shutdown(*sim_thread_group,, global_allocator /* todo */);
}


#scope_file

sim_proc :: (group: *Thread_Group, thread: *Thread, data: *void) -> Thread_Continue_Status {
    ZoneScoped();
    work := cast(*Sim_Work_Unit) data;

    brick := work.bricks[NEIGHBOUR_ZERO_INDEX];
    aux_brick := work.aux_bricks[NEIGHBOUR_ZERO_INDEX];

    for v_z : 0..7 {
    for v_x : 0..7 {
    for v_y : 0..7 {
        voxel_index := Brick_Indexer.get_index(v_x, v_y, v_z);
        voxel := *brick.data[voxel_index];
        aux_data := *aux_brick.data[voxel_index];

        if aux_data.last_tick_updated == g_time.current_fixed_tick then continue;

        aux_data.last_tick_updated = xx g_time.current_fixed_tick;

        if aux_data.lifetime > 1 {
            aux_data.lifetime -= 1;
            // keep bricks with non-zero lifetimes dirty to ensure they are updated next tick.
            work.dirty[NEIGHBOUR_ZERO_INDEX] = true;
        } 

        local_pos := Brick_Indexer.get_pos(voxel_index);

        if aux_data.lifetime == 1 {
            voxel.* = AIR;
            aux_data.* = .{};
            work.dirty[NEIGHBOUR_ZERO_INDEX] = true;
            continue;
        }

        if voxel.material == xx Simulated_Material.SAND {
            aux_data.vz = clamp(aux_data.vz - 1, -4, 4);

            grounded := true;

            // apply gravity
            delta_z := -1 * aux_data.vz;
            for < z: 1..delta_z {
                neighbour_pos := Vector3i.{local_pos.x, local_pos.y, local_pos.z - z};
                moved := move_to_neighbour_if_empty(work, local_pos, neighbour_pos);

                if moved {
                    local_pos = neighbour_pos;
                    grounded = false;
                    break z;
                }
            }

            // after checking gravity, move the sand particle down the pile if it is unstable.
            if grounded {
                stationary := true;
                for x: s32.[0, 1, -1] {
                    for y: s32.[0, 1, -1] {
                        if x == 0 && y == 0 then continue;

                        neighbour_pos := local_pos - Vector3i.{x, y, 1};

                        moved := move_to_neighbour_if_empty(work, local_pos, neighbour_pos);

                        if moved then {
                            stationary = false;
                            break x;
                        }
                    }
                }
                if stationary then aux_data.vz = 0;
            }
        }
    } } }

    return .CONTINUE;
}

Sim_Work_Unit :: struct {
    volume: *Simulated_Volume;

    bricks: [27] *Brick;
    aux_bricks: [27] *Aux_Brick;
    sector_indices: [27] u32;
    brick_indices: [27] u32;

    // outputs
    dirty: [27] bool;
}

get_neighbour_index :: inline (dx: s32, dy: s32, dz: s32) -> s32 {
    return (dx + 1) + (dy + 1) * 3 + (dz + 1) * 9;
}

get_neighbour :: (work: Sim_Work_Unit, neighbour_pos: Vector3i) -> s32, *Voxel, *Aux_Data {
    brick_offset := neighbour_pos >> 3;
    pos_in_brick := neighbour_pos & 7;

    neighbour_index := Brick_Indexer.get_index(pos_in_brick);

    neighbour_brick_index := get_neighbour_index(brick_offset.x, brick_offset.y, brick_offset.z);

    if work.bricks[neighbour_brick_index] == null then return -1, null, null;

    voxel_ptr   := *work.bricks[neighbour_brick_index].data[neighbour_index];
    aux_ptr     := *work.aux_bricks[neighbour_brick_index].data[neighbour_index];

    return neighbour_brick_index, voxel_ptr, aux_ptr;
}

move_to_neighbour_if_empty :: (work: *Sim_Work_Unit, voxel_pos: Vector3i, neighbour_pos: Vector3i) -> bool {
    self_index, voxel, aux_data := get_neighbour(work, voxel_pos);
    neighbour_brick_index, below_voxel, below_aux_data := get_neighbour(work, neighbour_pos);
    if neighbour_brick_index == -1 then return false;

    if below_voxel.* == AIR {
        swap(below_voxel, voxel);
        swap(below_aux_data, aux_data);
        work.dirty[self_index] = true;
        work.dirty[neighbour_brick_index] = true;
        return true;
    }

    return false;
}


NEIGHBOUR_ZERO_INDEX :: #run get_neighbour_index(0, 0, 0);

// generated with `get_neighbour_indices()`
NEIGHBOURS_LUT: [27] [26] u32 : .[
    .[1, 3, 4, 9, 10, 12, 13, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 2, 3, 4, 5, 9, 10, 11, 12, 13, 14, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[1, 4, 5, 10, 11, 13, 14, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 1, 4, 6, 7, 9, 10, 12, 13, 15, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[1, 2, 4, 7, 8, 10, 11, 13, 14, 16, 17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[3, 4, 7, 12, 13, 15, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[3, 4, 5, 6, 8, 12, 13, 14, 15, 16, 17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[4, 5, 7, 13, 14, 16, 17, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 1, 3, 4, 10, 12, 13, 18, 19, 21, 22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 1, 2, 3, 4, 5, 9, 11, 12, 13, 14, 18, 19, 20, 21, 22, 23, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[1, 2, 4, 5, 10, 13, 14, 19, 20, 22, 23, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 1, 3, 4, 6, 7, 9, 10, 13, 15, 16, 18, 19, 21, 22, 24, 25, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26],
    .[1, 2, 4, 5, 7, 8, 10, 11, 13, 16, 17, 19, 20, 22, 23, 25, 26, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[3, 4, 6, 7, 12, 13, 16, 21, 22, 24, 25, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[3, 4, 5, 6, 7, 8, 12, 13, 14, 15, 17, 21, 22, 23, 24, 25, 26, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[4, 5, 7, 8, 13, 14, 16, 22, 23, 25, 26, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[9, 10, 12, 13, 19, 21, 22, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[9, 10, 11, 12, 13, 14, 18, 20, 21, 22, 23, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[10, 11, 13, 14, 19, 22, 23, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[9, 10, 12, 13, 15, 16, 18, 19, 22, 24, 25, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 23, 24, 25, 26, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[10, 11, 13, 14, 16, 17, 19, 20, 22, 25, 26, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[12, 13, 15, 16, 21, 22, 25, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[12, 13, 14, 15, 16, 17, 21, 22, 23, 24, 26, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    .[13, 14, 16, 17, 22, 23, 25, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
];

// returns a list of linear indices of all neighbours of the given index.
get_neighbour_indices :: (index: int) -> [26] int, int {
    x := index % 3;
    y := (index / 3) % 3;
    z := index / 9;

    count := 0;

    out: [26] int;
    for dz: -1..1 {
        nz := z + dz;
        if nz < 0 || nz > 2 then continue;

        for dy: -1..1 {
            ny := y + dy;
            if ny < 0 || ny > 2 then continue;

            for dx: -1..1 {
                nx := x + dx;
                if nx < 0 || nx > 2 then continue;

                // skip self
                if dx == 0 && dy == 0 && dz == 0 then continue;

                out[count] = nx + ny*3 + nz*9;
                count += 1;
            }
        }
    }

    return out, count;
}

sim_thread_group: Thread_Group;
