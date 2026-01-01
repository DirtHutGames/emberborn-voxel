#scope_export

init_tonemap_pipeline :: () {
    success, tonemap_spv := compile_shader("assets/shaders/source/tonemap_cs.slang");
    assert(success);
    tonemap_pipeline = gpu_create_compute_pipeline(tonemap_spv);
}

destroy_tonemap_pipeline :: () {
    gpu_free_pipeline(tonemap_pipeline);
}

dispatch_tonemapping :: (cmd_buff: Gpu_Command_Buffer, view_data: *RenderViewData, output: Gpu_Texture_View) {
    width := view_data.gbuffer.extent.x;
    height := view_data.gbuffer.extent.y;

    params_cpu, params_gpu := gpu_arena_alloc(view_data.constant_buffer_allocator, Tonemap_Params);
    params_cpu.resolution[0] = width;
    params_cpu.resolution[1] = height;
    params_cpu.texel_size[0] = 1. / width;
    params_cpu.texel_size[1] = 1. / height;
    params_cpu.color = view_data.gbuffer.albedo_view;
    params_cpu.irradiance = view_data.gbuffer.irradiance_view;
    params_cpu.output = output;

    gpu_set_pipeline(cmd_buff, tonemap_pipeline);

    gpu_dispatch(cmd_buff, params_gpu, .[(width + 7) / 8, (height + 7) / 8, 1]);
}

#scope_file

Tonemap_Params :: struct {
    resolution: [2] u32;
    texel_size: [2] float;

    color: Gpu_Texture_View;
    irradiance: Gpu_Texture_View;
    output: Gpu_Texture_View;
}

tonemap_pipeline: Gpu_Pipeline;
