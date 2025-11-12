init_reproject_pipeline :: (file: string, bindless_set_layout: *RHIDescriptorSetLayout, offset_buffer_set_layout: *RHIDescriptorSetLayout) -> *RHIPipeline{
    used_bindless_bindings := RHIDescriptorSetLayoutBinding.[
        rhi_bindless_descriptor_set_layout_binding(.TEXTURE, 0, .ALL_STAGES),
        rhi_bindless_descriptor_set_layout_binding(.RW_TEXTURE, 0, .ALL_STAGES),
    ];

    used_offset_buffer_binding := RHIDescriptorSetLayoutBinding.[.{
        descriptor_type = .OFFSET_CONSTANT_BUFFER,
        binding = 0,
        space = 1,
        descriptor_count = 1,
        stage_flags = .COMPUTE_BIT,
    }];

    layout_decls := RHIDescriptorSetLayoutDecl.[
        .{bindless_set_layout, used_bindless_bindings},
        .{offset_buffer_set_layout, used_offset_buffer_binding },
    ];

    static_samplers := RHIStaticSamplerDesc.[
    ];

    pipeline_create_info: RHIComputePipelineCreateInfo;
    rhi_set_compute_shader(*pipeline_create_info, file);
    rhi_set_pipeline_layout_desc(*pipeline_create_info, layout_decls, 0, .COMPUTE_BIT, static_samplers, 0);

    reproject_pipeline = rhi_compute_pipeline_build(pipeline_create_info);
    return *reproject_pipeline;
}

destroy_reproject_pipeline :: () { 
    rhi_compute_pipeline_destroy(reproject_pipeline);
}

dispatch_reproject :: (rg: *RenderGraph, view_data: *RenderViewData) {
    Pass_Data :: struct {
        view_data: *RenderViewData;
    }

    pass_data := rdg_allocate_pass_data(rg, Pass_Data);
    pass_data.view_data = view_data;

    usage_descs := RDGResourceUsageDesc.[
        .{ view_handle = view_data.gbuffer.albedo, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.prev_albedo, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.irradiance, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.prev_irradiance, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.depth, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.prev_depth, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.history_len, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
    ];

    rdg_add_pass(rg, "Reproject", .GRAPHICS, usage_descs, pass_data, (cmd_list: *RHICmdList, pass_data_ptr: *void) {
        pass_data := cast(*Pass_Data) pass_data_ptr;
        view_data := pass_data.view_data;
        gbuffer := pass_data.view_data.gbuffer;

        pass_consts: Reproject_Pass_Consts;
        pass_consts.albedo = rdg_get_bindless_handle(gbuffer.albedo, .RW_TEXTURE);
        pass_consts.prev_albedo = rdg_get_bindless_handle(gbuffer.prev_albedo, .RW_TEXTURE);

        pass_consts.irradiance = rdg_get_bindless_handle(gbuffer.irradiance, .RW_TEXTURE);
        pass_consts.prev_irradiance = rdg_get_bindless_handle(gbuffer.prev_irradiance, .RW_TEXTURE);

        pass_consts.depth = rdg_get_bindless_handle(gbuffer.depth, .RW_TEXTURE);
        pass_consts.prev_depth = rdg_get_bindless_handle(gbuffer.prev_depth, .RW_TEXTURE);

        pass_consts.moments = rdg_get_bindless_handle(gbuffer.moments, .RW_TEXTURE);
        pass_consts.prev_moments = rdg_get_bindless_handle(gbuffer.prev_moments, .RW_TEXTURE);

        pass_consts.history_len = rdg_get_bindless_handle(gbuffer.history_len, .RW_TEXTURE);

        pass_consts.proj_mat = view_data.camera_proj;
        pass_consts.history_proj_mat = view_data.prev_camera_proj;
        pass_consts.inv_proj_mat = get_inverse_screen_proj(pass_consts.proj_mat, .{xx pass_data.view_data.gbuffer.extent.width, xx pass_data.view_data.gbuffer.extent.height});
        pass_consts.history_inv_proj_mat = get_inverse_screen_proj(pass_consts.history_proj_mat, .{xx pass_data.view_data.gbuffer.extent.width, xx pass_data.view_data.gbuffer.extent.height});
        pass_consts.origin_delta = view_data.camera_pos - view_data.prev_camera_pos;

        pass_consts.num_steady_frames = g_num_steady_frames;

        pass_const_addr := rhi_upload_struct(view_data.constant_buffer_allocator, .OFFSET_CONSTANT_BUFFER, pass_consts);

        rhi_cmd_bind_pipeline(cmd_list, reproject_pipeline);
        rhi_cmd_bind_descriptor_sets(cmd_list, reproject_pipeline, 0, .[pass_data.view_data.bindless_set, view_data.offset_buffer_set], .[xx pass_const_addr]);

        render_res := pass_data.view_data.gbuffer.extent;
        groups_x := (render_res.width + 7) / 8;
        groups_y := (render_res.height + 7) / 8;

        rhi_cmd_dispatch(cmd_list, groups_x, groups_y, 1);
    });
}

Reproject_Pass_Consts :: struct {
    albedo, prev_albedo: u32;
    irradiance, prev_irradiance: u32;
    depth, prev_depth: u32;
    moments, prev_moments: u32;
    history_len: u32;

    proj_mat, history_proj_mat: Matrix4;
    inv_proj_mat, history_inv_proj_mat: Matrix4;
    origin_delta: Vector3;

    num_steady_frames: u32;
}

reproject_pipeline: RHIComputePipeline;
