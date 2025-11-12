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

init_voxel_render_pipeline :: (shader: string, bindless_set_layout: *RHIDescriptorSetLayout, offset_layout: *RHIDescriptorSetLayout) -> *RHIPipeline {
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
    ];

    static_samplers := RHIStaticSamplerDesc.[
        rhi_static_linear_clamp_sampler(0, 0, .COMPUTE_BIT),
    ];

    pipeline_create_info: RHIComputePipelineCreateInfo;
    rhi_set_compute_shader(*pipeline_create_info, shader);
    rhi_set_pipeline_layout_desc(*pipeline_create_info, layout_decls, size_of(Voxel_Render_Push_Consts), .COMPUTE_BIT, static_samplers, 1);

    voxel_render_pipeline = rhi_compute_pipeline_build(pipeline_create_info);
    return *voxel_render_pipeline;
}

destroy_voxel_render_pipeline :: () {
    rhi_compute_pipeline_destroy(voxel_render_pipeline);
}

render_voxel_data :: (rg: *RenderGraph, view_data: *RenderViewData, world: *World) {
    render_res := Vector2u.{view_data.scene_texture_size.width, view_data.scene_texture_size.height};

    gpu_scene: Gpu_Voxel_Scene;
    gpu_scene.volumes.allocator = rdg_frame_allocator(rg);
    gpu_scene.lights.allocator = rdg_frame_allocator(rg);

    for each_entity_with(world, Position, Rotation, Voxel_Volume) {
        if it._Voxel_Volume.arena == null then continue;

        translation := make_translation_matrix4(it._Position);
        rotation := rotation_matrix(Matrix4, it._Rotation);

        rel_transform := make_translation_matrix4(it._Voxel_Volume.relative_transform);

        transform := translation * rotation * rel_transform;

        gpu_volume := as_gpu(it._Voxel_Volume, transform);
        if ensure(gpu_volume.storage != 0 && gpu_volume.palette != 0 && gpu_volume.occupancy != 0) {
            array_add(*gpu_scene.volumes, gpu_volume);
        }
    }

    for each_entity(world, Point_Light) {
        array_add(*gpu_scene.lights, .{position = it.position, color = it.color, intensity = it.intensity, radius = it.radius});
    }

    if gpu_scene.volumes.count == 0 {
        return;
    }

    gpu_scene_desc: RDGBufferDescription;
    gpu_scene_desc.size = cast(u64) (size_of(Gpu_Voxel_Volume) * gpu_scene.volumes.count);
    gpu_scene_desc.usage = .STRUCTURED_BUFFER_BIT | .SHADER_DEVICE_ADDRESS_BIT;
    gpu_scene_desc.debug_name = "GPU Voxel Scene";
    gpu_scene_desc.host_visible = true;

    gpu_scene_buffer := rdg_create_buffer(rg, gpu_scene_desc);

    gpu_lights_desc: RDGBufferDescription;
    gpu_lights_desc.size = cast(u64) (size_of(Gpu_Point_Light) * gpu_scene.lights.count);
    gpu_lights_desc.usage = .STRUCTURED_BUFFER_BIT | .SHADER_DEVICE_ADDRESS_BIT;
    gpu_lights_desc.debug_name = "GPU Light Scene";
    gpu_lights_desc.host_visible = true;
    gpu_lights_buffer := rdg_create_buffer(rg, gpu_lights_desc);

    Pass_Data :: struct {
        view_data: *RenderViewData;
        gpu_scene: Gpu_Voxel_Scene;
        gpu_scene_buffer: RDGResourceViewHandle;
        gpu_lights_buffer: RDGResourceViewHandle;
    }

    pass_data := rdg_allocate_pass_data(rg, Pass_Data);
    pass_data.view_data = view_data;
    pass_data.gpu_scene = gpu_scene;
    pass_data.gpu_scene_buffer = rdg_create_buffer_view(rg, gpu_scene_buffer, "GPU Voxel Scene View");
    pass_data.gpu_lights_buffer = rdg_create_buffer_view(rg, gpu_lights_buffer, "GPU Lights Scene View");


    usage_descs := RDGResourceUsageDesc.[
        .{ view_handle = view_data.gbuffer.albedo, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.irradiance, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = view_data.gbuffer.depth, state_and_stage = .{.RW_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = gpu_scene_buffer, state_and_stage = .{.READ_RESOURCE, .COMPUTE_SHADER_BIT }},
        .{ view_handle = gpu_lights_buffer, state_and_stage = .{.READ_RESOURCE, .COMPUTE_SHADER_BIT }},
    ];

    rdg_add_pass(rg, "Voxel Pass", .GRAPHICS, usage_descs, pass_data, (cmd_list: *RHICmdList, pass_data_ptr: *void) {
        pass_data := cast(*Pass_Data)pass_data_ptr;
        view_data := pass_data.view_data;

        gpu_scene_buffer := rdg_get_buffer(pass_data.gpu_scene_buffer);
        {
            mapped := cast(*Gpu_Voxel_Volume) rhi_buffer_map(gpu_scene_buffer);
            for pass_data.gpu_scene.volumes {
                mapped[it_index] = it;
            }

            rhi_buffer_flush(gpu_scene_buffer);
            rhi_buffer_unmap(gpu_scene_buffer);
        }

        gpu_lights_buffer := rdg_get_buffer(pass_data.gpu_lights_buffer);
        {
            mapped := cast(*Gpu_Point_Light) rhi_buffer_map(gpu_lights_buffer);
            for pass_data.gpu_scene.lights {
                mapped[it_index] = it;
            }

            rhi_buffer_flush(gpu_lights_buffer);
            rhi_buffer_unmap(gpu_lights_buffer);
        }

        push_consts: Voxel_Render_Push_Consts;

        push_consts.volumes = gpu_scene_buffer.device_address;
        push_consts.num_volumes = cast(u32) pass_data.gpu_scene.volumes.count;

        push_consts.lights = gpu_lights_buffer.device_address;
        push_consts.num_lights = cast(u32) pass_data.gpu_scene.lights.count;

        push_consts.albedo_tex = rdg_get_bindless_handle(pass_data.view_data.gbuffer.albedo, .RW_TEXTURE);
        push_consts.irradiance_tex = rdg_get_bindless_handle(pass_data.view_data.gbuffer.irradiance, .RW_TEXTURE);
        push_consts.depth_tex = rdg_get_bindless_handle(pass_data.view_data.gbuffer.depth, .RW_TEXTURE);
        push_consts.blue_noise = get_texture_view_index(g_blue_noise);

        push_consts.proj_mat = pass_data.view_data.camera_proj;

        push_consts.inv_proj_mat = get_inverse_screen_proj(push_consts.proj_mat, .{xx pass_data.view_data.gbuffer.extent.width, xx pass_data.view_data.gbuffer.extent.height});
        push_consts.origin_frac = frac(pass_data.view_data.camera_pos);
        push_consts.view_origin = floor(pass_data.view_data.camera_pos);

        push_consts.frame_number = xx g_time.current_tick;
        push_consts.num_steady_frames = xx g_num_steady_frames;


        rhi_cmd_bind_pipeline(cmd_list, voxel_render_pipeline);

        rhi_cmd_bind_descriptor_sets(cmd_list, voxel_render_pipeline, 0, .[pass_data.view_data.bindless_set], .[]);

        rhi_cmd_push_constants(cmd_list,voxel_render_pipeline, .COMPUTE_BIT, 0, size_of(type_of(push_consts)), *push_consts);

        render_res := pass_data.view_data.gbuffer.extent;
        groups_x := (render_res.width + 7) / 8;
        groups_y := (render_res.height + 7) / 8;

        rhi_cmd_dispatch(cmd_list, groups_x, groups_y, 1);
    });
}

Voxel_Render_Push_Consts :: struct {
    volumes: VkDeviceAddress; // [] Gpu_Voxel_Volume
    lights: VkDeviceAddress; // [] Gpu_Point_Light

    albedo_tex: u32;
    irradiance_tex: u32;
    depth_tex: u32;

    proj_mat, inv_proj_mat: Matrix4;
    origin_frac: Vector3;
    view_origin: Vector3i;

    blue_noise: u32;

    frame_number: u32;
    num_steady_frames: u32;

    num_volumes: u32;
    num_lights: u32;
}

Voxel_Render_Pass_Consts :: struct {
}

voxel_render_pipeline: RHIComputePipeline;
