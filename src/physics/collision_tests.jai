voxel_vs_box :: (volume: *Voxel_Volume, volume_local_box: AABB, debug_worldspace_position: Vector3 = .{}) -> (float, Vector3) {
    local_bounds := get_coarse_bounds(volume);
    overlap := intersect(local_bounds, volume_local_box);

    // test every voxel in the overlap region:
    min_pos := max(make_vector3i(0), floor(overlap.min));
    max_pos := max(make_vector3i(0), ceil(overlap.max));

    max_penetration_vector: Vector3;
    max_depth := 0.;
    for f: min_pos.forward..max_pos.forward-1 {
        for l: min_pos.left..max_pos.left-1 {
            for u: min_pos.up..max_pos.up-1 {
                pos := Vector3i.{forward = xx f, left = xx l, up = xx u};
                if get_voxel(volume, pos) != AIR {
                    voxel_box := make_aabb(make_vector3(pos) + make_vector3(0.5), make_vector3(1));

                    if show_collisions {
                        draw_debug_box(translate(voxel_box, debug_worldspace_position), lifetime = g_time.FIXED_TIME_STEP);
                    }

                    minkowsky := minkowsky_difference(voxel_box, volume_local_box);
                    penetration_vector := closest_point_on_aabb(minkowsky, .{0, 0, 0});
                    depth := length(penetration_vector);
                    if depth > max_depth {
                        max_penetration_vector = penetration_vector;
                        max_depth = depth;
                    }
                }
            }
        }
    }
    return max_depth, max_penetration_vector;
}

voxel_vs_box_fast :: (volume: *Voxel_Volume, volume_local_box: AABB, debug_worldspace_position: Vector3 = .{}) -> (float, Vector3) {
    max_penetration_vector: Vector3;
    max_depth := 0.;

    for * volume.sectors {
        sector := it;
        sector_index := it_index;

        sector_pos := SECTOR_SIZE * World_Sector_Indexer.get_pos(sector_index);
        sector_bounds := AABB.{make_vector3(sector_pos), make_vector3(sector_pos + SECTOR_SIZE), true};

        if intersects(volume_local_box, sector_bounds) {
            for brick_index : Bit_Iter.{get_allocation_mask(sector)} {
                brick := get_brick(sector, brick_index);
                brick_pos := sector_pos + Mask_Indexer.get_pos(brick_index) * Brick_Indexer.SIZE;
                brick_bounds := AABB.{make_vector3(brick_pos) , make_vector3((brick_pos) + Brick_Indexer.SIZE), true};

                if intersects(volume_local_box, brick_bounds) {
                    occ_mask: [Brick.NUM_VOXELS / 64] u64;
                    get_occupancy_mask(brick, occ_mask);
                    for mask, occ_index : occ_mask {
                        for mask_index : Bit_Iter.{mask} {
                            voxel_index := occ_index * Brick.NUM_VOXELS + mask_index;

                            pos := make_vector3(brick_pos + Brick_Indexer.get_pos(voxel_index)) + volume.relative_transform;
                            voxel_box := make_aabb(pos + make_vector3(0.5), make_vector3(1));

                            if intersects(voxel_box, volume_local_box) {
                                minkowsky := minkowsky_difference(voxel_box, volume_local_box);
                                penetration_vector := closest_point_on_aabb(minkowsky, .{0, 0, 0});
                                depth := length(penetration_vector);
                                if depth > max_depth {
                                    max_penetration_vector = penetration_vector;
                                    max_depth = depth;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    return max_depth, max_penetration_vector;
}
