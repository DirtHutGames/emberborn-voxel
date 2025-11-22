load_vox_model :: (filepath: string, volume: *Voxel_Volume) {
    file_data, success := read_entire_file(filepath);
    if !success {
        log_error("Failed to read file: %\n", filepath);
        return;
    }
    defer free(file_data);

    vox_scene := ogt_vox_read_scene(file_data.data, xx file_data.count);
    defer ogt_vox_free(vox_scene);

    num_voxels := 0;
    // first pass to find the most negative so we can renormalize everything
    min_pos: Vector3i;
    for instance_index : 0..vox_scene.num_instances.(s32)-1 {
        instance := vox_scene.instances[instance_index];
        model := vox_scene.models[instance.model_index];

        offset_pivot := Vector3.{
            floor(-1 * (model.size_x - 1) * 0.5),
            floor(-1 * (model.size_y - 1) * 0.5),
            floor(-1 * (model.size_z - 1) * 0.5),
        };
        rotate_pivot := Vector3.{
             ((model.size_x - 1) * 0.5),
             ((model.size_y - 1) * 0.5),
             ((model.size_z - 1) * 0.5),
        };

        for z: 0..model.size_z-1 {
            for y: 0..model.size_y-1 {
                for x: 0..model.size_x-1 {
                    idx := x + y * model.size_x + z * model.size_x * model.size_y;

                    if model.voxel_data[idx] == 0 continue;
                    local := Vector3.{ cast(float)x, cast(float)y, cast(float)z };
                    local_centered := local - rotate_pivot;
                    world_pos_f := rotate(instance.transform, local_centered);
                    world_pos_f += rotate_pivot + offset_pivot + make_vector3(get_translation(instance.transform));

                    world_pos := Vector3i.{
                        cast(s32) floor(world_pos_f.x),
                        cast(s32) floor(world_pos_f.y),
                        cast(s32) floor(world_pos_f.z),
                    };

                    min_pos = min(min_pos, world_pos);
                    num_voxels += 1;
                }
            }
        }
    }
    min_pos *= -1;

    for instance_index : 0..vox_scene.num_instances.(s32)-1 {
        instance := vox_scene.instances[instance_index];
        model := vox_scene.models[instance.model_index];

        offset_pivot := Vector3.{
            floor(-1 * (model.size_x - 1) * 0.5),
            floor(-1 * (model.size_y - 1) * 0.5),
            floor(-1 * (model.size_z - 1) * 0.5),
        };
        rotate_pivot := Vector3.{
             ((model.size_x - 1) * 0.5),
             ((model.size_y - 1) * 0.5),
             ((model.size_z - 1) * 0.5),
        };

        for z: 0..model.size_z-1 {
            for y: 0..model.size_y-1 {
                for x: 0..model.size_x-1 {
                    idx := x + y * model.size_x + z * model.size_x * model.size_y;

                    if model.voxel_data[idx] == 0 continue;
                    local := Vector3.{ cast(float)x, cast(float)y, cast(float)z };
                    local_centered := local - rotate_pivot;
                    world_pos_f := rotate(instance.transform, local_centered);
                    world_pos_f += rotate_pivot + offset_pivot + make_vector3(get_translation(instance.transform));

                    world_pos := Vector3i.{
                        cast(s32) floor(world_pos_f.x),
                        cast(s32) floor(world_pos_f.y),
                        cast(s32) floor(world_pos_f.z),
                    };

                    world_pos += min_pos;

                    set_voxel(volume, world_pos, .{model.voxel_data[idx]});
                }
            }
        }
    }

    for 1..255{
        volume.palette[it] = to_material(vox_scene.palette.color[it]); 
    }

    volume.relative_transform = -1 * make_vector3(min_pos);

    log("Loaded vox model \"%\" (% voxels)", filepath, formatInt(num_voxels, digits_per_comma = 3, comma_string = ","));
}

#scope_file

rotate :: (t: ogt_vox_transform, p: Vector3) -> Vector3 {
    result: Vector3;
    result.x = (p.x*t.m00 + p.y*t.m10 + p.z*t.m20 );
    result.y = (p.x*t.m01 + p.y*t.m11 + p.z*t.m21 );
    result.z = (p.x*t.m02 + p.y*t.m12 + p.z*t.m22 );
    return result;
}

get_translation :: inline (t: ogt_vox_transform) -> Vector3i {
    translation: Vector3i;
    translation.x = cast(s32) t.m30;
    translation.y = cast(s32) t.m31;
    translation.z = cast(s32) t.m32;
    return translation;
}


to_material :: (vox_rgba: ogt_vox_rgba) -> Material {
    result: Material;

    result.color[0] = vox_rgba.r;
    result.color[1] = vox_rgba.g;
    result.color[2] = vox_rgba.b;

    return result;
}

#import "ogt_vox";