load_vox_model :: (filepath: string, volume: *Voxel_Volume) {
    file_data, success := read_entire_file(filepath);
    if !success {
        log_error("Failed to read file: %\n", filepath);
        return;
    }
    defer free(file_data);

    vox_scene := ogt_vox_read_scene(file_data.data, xx file_data.count);
    defer ogt_vox_free(vox_scene);

    // first pass to find the most negative so we can renormalize everything
    min_pos: Vector3i;
    for instance_index : 0..vox_scene.num_instances.(s32)-1 {
        instance := vox_scene.instances[instance_index];
        t := get_translation(instance.transform);
        min_pos = min(min_pos, t);
    }
    min_pos *= -1;

    for instance_index : 0..vox_scene.num_instances.(s32)-1 {
        instance := vox_scene.instances[instance_index];

        model := vox_scene.models[instance.model_index];
        for z: 0..model.size_z-1 {
            for y: 0..model.size_y-1 {
                for x: 0..model.size_x-1 {
                    idx := x + y * model.size_x + z * model.size_x * model.size_y;

                    pos := Vector3i.{xx x, xx y, xx z};
                    pos.x += cast(s32) instance.transform.m30;
                    pos.y += cast(s32) instance.transform.m31;
                    pos.z += cast(s32) instance.transform.m32;
                    if model.voxel_data[idx] != 0 {
                        voxel_pos: Vector3i;
                        voxel_pos.x = pos.x;
                        voxel_pos.y = pos.y;
                        voxel_pos.z = pos.z;
                        voxel_pos += min_pos;
                        set_voxel(volume, voxel_pos, .{model.voxel_data[idx]});
                    }
                }
            }
        }
    }

    for 1..255{
        volume.palette[it] = to_material(vox_scene.palette.color[it]); 
    }

    volume.relative_transform = -1 * make_vector3(min_pos);

    return;
}

#scope_file

transform :: (t: ogt_vox_transform, p: Vector3i) -> Vector3i {
    result: Vector3i;

    result.x = cast(s32)(p.x*t.m00 + p.y*t.m10 + p.z*t.m20 + t.m30);
    result.y = cast(s32)(p.x*t.m01 + p.y*t.m11 + p.z*t.m21 + t.m31);
    result.z = cast(s32)(p.x*t.m02 + p.y*t.m12 + p.z*t.m22 + t.m32);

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