Gpu_Voxel_Scene :: struct {
    volumes: [..] Gpu_Voxel_Volume;
    lights: [..] Gpu_Point_Light;
}

Gpu_Point_Light :: struct {
    position: Vector3;
    color: Vector3;
    intensity: float;
    radius: float;
}

init_voxel_render_pipeline :: () {
    success, compute_spv := compile_shader("assets/shaders/source/voxel_render_cs.slang");
    assert(success);
    voxel_render_pipeline = gpu_create_compute_pipeline(compute_spv);
}

destroy_voxel_render_pipeline :: () {
    gpu_free_pipeline(voxel_render_pipeline);
}

render_voxel_data :: (cmd_buff: Gpu_Command_Buffer, view_data: *RenderViewData, world: *World) {
    volumes: [..] Gpu_Voxel_Volume;
    volumes.allocator = frame_allocator();
    for each_entity_with(world, Position, Rotation, Voxel_Volume) {
        if it._Voxel_Volume.arena == null then continue;

        translation := make_translation_matrix4(it._Position);
        rotation := rotation_matrix(Matrix4, it._Rotation);

        rel_transform := make_translation_matrix4(it._Voxel_Volume.relative_transform);

        transform := translation * rotation * rel_transform;

        gpu_volume := as_gpu(it._Voxel_Volume, transform);
        if ensure(gpu_volume.storage != 0 && gpu_volume.palette != 0 && gpu_volume.occupancy != 0) {
            array_add(*volumes, gpu_volume);
        }
    }

    if volumes.count == 0 {
        return;
    }

    gpu_scene_cpu, gpu_scene := gpu_arena_array_alloc(view_data.vertex_buffer_allocator, Gpu_Voxel_Volume, volumes.count);
    memcpy(gpu_scene_cpu.data, volumes.data, volumes.count * size_of(Gpu_Voxel_Volume));

    lights: [..] Gpu_Point_Light;
    lights.allocator = frame_allocator();
    for each_entity(world, Point_Light) {
        array_add(*lights, .{position = it.position, color = it.color, intensity = it.intensity, radius = it.radius});
    }

    gpu_lights_cpu, gpu_lights := gpu_arena_array_alloc(view_data.vertex_buffer_allocator, Gpu_Point_Light, lights.count);
    memcpy(gpu_lights_cpu.data, lights.data, lights.count * size_of(Gpu_Point_Light));

    params_cpu, params_gpu := gpu_arena_alloc(view_data.constant_buffer_allocator, Voxel_Render_Params);

    params_cpu.volumes = gpu_scene;
    params_cpu.num_volumes = gpu_scene_cpu.count.(u32);

    params_cpu.lights = gpu_lights;
    params_cpu.num_lights = lights.count.(u32);

    params_cpu.albedo_tex = view_data.gbuffer.albedo_view;
    params_cpu.irradiance_tex = view_data.gbuffer.irradiance_view;
    params_cpu.depth_tex = view_data.gbuffer.depth_view;

    params_cpu.proj_mat = view_data.camera_proj;

    params_cpu.inv_proj_mat = get_inverse_screen_proj(params_cpu.proj_mat, .{xx view_data.gbuffer.extent.x, xx view_data.gbuffer.extent.y});
    params_cpu.origin_frac = frac(view_data.camera_pos);
    params_cpu.view_origin = floor(view_data.camera_pos);

    params_cpu.frame_number = xx g_time.current_tick;

    gpu_set_pipeline(cmd_buff, voxel_render_pipeline);


    render_res := view_data.gbuffer.extent;
    groups_x := (render_res.x + 7) / 8;
    groups_y := (render_res.y + 7) / 8;
    gpu_dispatch(cmd_buff, params_gpu, .[groups_x, groups_y, 1]);
}

Voxel_Render_Params :: struct {
    volumes: Gpu_Ptr; // [] Gpu_Voxel_Volume
    lights: Gpu_Ptr; // [] Gpu_Point_Light

    albedo_tex: Gpu_Texture_View;
    irradiance_tex: Gpu_Texture_View;
    depth_tex: Gpu_Texture_View;

    proj_mat, inv_proj_mat: Matrix4;
    origin_frac: Vector3;
    view_origin: Vector3i;

    blue_noise: Gpu_Texture_View;

    frame_number: u32;
    num_steady_frames: u32;

    num_volumes: u32;
    num_lights: u32;
}

voxel_render_pipeline: Gpu_Pipeline;
