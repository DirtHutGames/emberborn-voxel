fill_space :: (volume: *Voxel_Volume, min: Vector3, max: Vector3, material: u8) {
    for f: min.forward.(u32)..max.forward.(u32)-1 {
        for l: min.left.(u32)..max.left.(u32)-1 {
            for u: min.up.(u32)..max.up.(u32)-1 {
                set_voxel(volume, .{forward = xx f, left = xx l, up = xx u}, .{material});
            }
        }
    }
}

fill_bricks_in_region :: (volume: *Voxel_Volume, region: AABB, material: u8) {
    if USE_AVX2 || USE_AVX512 {
        traverse_region_simd(volume, region, #code {
            mat := `material;
            if USE_AVX512 {
                #asm AVX, AVX2, AVX512BW {
                    pbroadcastb voxels, `mat; // broadcast (splat, fill, copy) the value "mat" into the voxels register
                }
            } else {
                #asm AVX, AVX2 {
                    movd t:, `mat;
                    pbroadcastb voxels, t;
                }
            }
        }, filter = #code {
            sector_mask = ~0; // #todo: fine grained filter over just the region instead of just the sectors
        }, create_empty = true);
    } else {
        traverse_region(volume, region, #code {
            voxel.material = `material;
        }, filter = #code {
            for brick_index : 0..64-1 {
                brick_pos := make_vector3(sector_pos + Mask_Indexer.get_pos(brick_index) * Brick_Indexer.SIZE);
                if is_inside(brick_pos, region) {
                    sector_mask |= ((cast(u64)1) << brick_index);
                }
            }
        }, create_empty = true);
    }
}

fill_sector :: (volume: *Voxel_Volume, sector_pos: Vector3i, material: u8) {
    sector := get_sector(volume, sector_pos, create = true, mark_as_dirty = ~0);

    for 0..64-1 {
        brick := get_brick(sector, it.(u32), create = true);
        for voxel_index : 0..Brick.NUM_VOXELS-1 {
            brick.data[voxel_index] = .{material};
        }
    }
}

replace_space :: (volume: *Voxel_Volume, min: Vector3, max: Vector3, material_to_replace: u8, material: u8) {
    for f: min.forward.(u32)..max.forward.(u32)-1 {
        for l: min.left.(u32)..max.left.(u32)-1 {
            for u: min.up.(u32)..max.up.(u32)-1 {
                if get_voxel(volume, .{forward = xx f, left = xx l, up = xx u}).material == material_to_replace {
                    set_voxel(volume, .{forward = xx f, left = xx l, up = xx u}, .{material});
                }
            }
        }
    }
}

fill_sphere :: (volume: *Voxel_Volume, location: Vector3, radius: float, material_to_set: u8) {
    min := location - .{radius, radius, radius};
    max := location + .{radius, radius, radius};
    for f: min.forward.(s32)..max.forward.(s32)-1 {
        for l: min.left.(s32)..max.left.(s32)-1 {
            for u: min.up.(s32)..max.up.(s32)-1 {
                vox_pos := Vector3.{forward = xx f, left = xx l, up = xx u};
                if distance(location, vox_pos) <= radius {
                    set_voxel(volume, .{forward = xx f, left = xx l, up = xx u}, .{material_to_set});
                    lifetime := random_get_within_range(10, 200).(s16);
                    set_aux_data(volume, .{forward = xx f, left = xx l, up = xx u}, .{lifetime = lifetime});
                }
            }
        }
    }
}

replace_sphere :: (volume: *Voxel_Volume, location: Vector3, radius: float, material_to_replace: u8, material_to_set: u8) {
    min := location - .{radius, radius, radius};
    max := location + .{radius, radius, radius};
    for f: min.forward.(s32)..max.forward.(s32)-1 {
        for l: min.left.(s32)..max.left.(s32)-1 {
            for u: min.up.(s32)..max.up.(s32)-1 {
                vox_pos := Vector3.{forward = xx f, left = xx l, up = xx u};
                if distance(location, vox_pos) <= radius {
                    if get_voxel(volume, .{forward = xx f, left = xx l, up = xx u}).material == material_to_replace {
                        set_voxel(volume, .{forward = xx f, left = xx l, up = xx u}, .{material_to_set});
                    }
                }
            }
        }
    }
}

brush_delay :: 0.050; // s
brush_cooldown := 0.;

build_stuff :: (world: *World) {
    if brush_cooldown <= 0. && test_flag_bit(hal_input_button_states[#char "f"], .DOWN) {
        mouse_x, mouse_y := get_mouse_cursor_pos();
        mouse_uv := Vector2.{ mouse_x.(float) / g_window_width.(float), mouse_y.(float) / g_window_height.(float)} * 2. - make_vector2(1.);

        success, inv_proj := inverse(main_camera.view_proj);
        ensure(success);

        near_pos := inv_proj * make_vector4(mouse_uv, 0, 1.);
        far_pos := near_pos + column(inv_proj, 2);

        dir := normalize(far_pos.xyz * (1. / far_pos.w));

        for each_entity(world, Voxel_Entity) {
            hit := ray_cast(*it.volume, main_camera.position - it.position, dir);

            if hit.distance > 0 {
                fill_sphere(*it.volume, make_vector3(hit.voxel_pos), cast(float) brush_size, current_material);
                brush_cooldown = brush_delay;
            }
        }
        for each_entity(world, Simulated_Voxel_Entity) {
            hit := ray_cast(*it.volume, main_camera.position - it.position, dir);

            if hit.distance > 0 {
                fill_sphere(*it.volume, make_vector3(hit.voxel_pos), cast(float) brush_size, current_material);
                brush_cooldown = brush_delay;
            }
        }
    }
    brush_cooldown -= context.timestep;
}
