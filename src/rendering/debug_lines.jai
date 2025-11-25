Debug_Line :: struct {
    a: Vertex3D;
    b: Vertex3D;
    lifetime: float;
}

draw_debug_line :: (start: Vector3, end: Vector3, color: Vector3 = .{1., 0., 0.}, lifetime: float = context.timestep) {
    xar_add(*lines_to_draw, .{.{start, color}, .{end, color}, lifetime},, arena_allocator(persistent_arena));
}

draw_debug_box :: (using aabb: AABB, color: Vector3 = .{1., 0., 0.}, lifetime: float = context.timestep) {
    // Extract all 8 corners
    p000 := Vertex3D.{.{min.x, min.y, min.z}, color};
    p100 := Vertex3D.{.{max.x, min.y, min.z}, color};
    p010 := Vertex3D.{.{min.x, max.y, min.z}, color};
    p110 := Vertex3D.{.{max.x, max.y, min.z}, color};

    p001 := Vertex3D.{.{min.x, min.y, max.z}, color};
    p101 := Vertex3D.{.{max.x, min.y, max.z}, color};
    p011 := Vertex3D.{.{min.x, max.y, max.z}, color};
    p111 := Vertex3D.{.{max.x, max.y, max.z}, color};

    push_arena(persistent_arena);
    xar_add(*lines_to_draw, .{p000, p100, lifetime});
    xar_add(*lines_to_draw, .{p100, p110, lifetime});
    xar_add(*lines_to_draw, .{p110, p010, lifetime});
    xar_add(*lines_to_draw, .{p010, p000, lifetime});

    xar_add(*lines_to_draw, .{p001, p101, lifetime});
    xar_add(*lines_to_draw, .{p101, p111, lifetime});
    xar_add(*lines_to_draw, .{p111, p011, lifetime});
    xar_add(*lines_to_draw, .{p011, p001, lifetime});

    xar_add(*lines_to_draw, .{p000, p001, lifetime});
    xar_add(*lines_to_draw, .{p100, p101, lifetime});
    xar_add(*lines_to_draw, .{p110, p111, lifetime});
    xar_add(*lines_to_draw, .{p010, p011, lifetime});
}


init_debugline_pipeline :: (bindless_set_layout: *RHIDescriptorSetLayout, offset_buffer_set_layout: *RHIDescriptorSetLayout) {
    render_target_formats := RHIFormat.[
        .B8G8R8A8_UNORM,
    ];

    blend_states := RHIPipelineColorBlendAttachmentState.[
        .{
            blend_enable = true,
            src_color_blend_factor = .SRC_ALPHA,
            dst_color_blend_factor = .ONE_MINUS_SRC_ALPHA,
            color_blend_op = .ADD,
            src_alpha_blend_factor = .ONE,
            dst_alpha_blend_factor = .ONE,
            alpha_blend_op = .ADD,
        }
    ];

    attribute_descs := RHIVertexInputAttributeDesc.[
        .{ "VERTEX_POSITION", 0, 0, .R32G32B32_SFLOAT, xx offset_of(Vertex3D, "pos")},
        .{ "COLOR", 1, 0, .R32G32B32_SFLOAT, xx offset_of(Vertex3D, "color")},
    ];

    binding_descs := RHIVertexInputBindingDesc.[
        .{0, size_of(Vertex3D), .VERTEX },
    ];


    create_info := rhi_default_graphics_pipeline_create_info();
    rhi_set_vertex_shader(*create_info, "debug_line_vs");
    rhi_set_pixel_shader(*create_info, "debug_line_ps");
    rhi_set_vertex_binding_descs(*create_info, binding_descs);
    rhi_set_vertex_attrib_descs(*create_info, attribute_descs);
    rhi_set_color_blend_attachments(*create_info, blend_states);
    rhi_set_depth_test(*create_info, false, false, .LESS_OR_EQUAL);
    rhi_set_dynamic_state(*create_info, .VIEWPORT_BIT | .SCISSOR_BIT);
    rhi_set_color_attachment_formats(*create_info, render_target_formats);
    rhi_set_input_assembly_state(*create_info, .LINE_LIST, false);

    used_offset_buffer_binding := RHIDescriptorSetLayoutBinding.[.{
        descriptor_type = .OFFSET_CONSTANT_BUFFER,
        binding = 0,
        space = 0,
        descriptor_count = 1,
        stage_flags = .ALL_STAGES,
    }];

    used_bindless_bindings := RHIDescriptorSetLayoutBinding.[
    ];

    layout_decls := RHIDescriptorSetLayoutDecl.[
        .{offset_buffer_set_layout, used_offset_buffer_binding },
        .{bindless_set_layout, used_bindless_bindings }
    ];

    static_samplers := RHIStaticSamplerDesc.[
    ];

    push_const_size: u32 = size_of(Debug_Line_Push_Consts);

    rhi_set_pipeline_layout_desc(*create_info, layout_decls, push_const_size, .VERTEX_BIT | .PIXEL_BIT, static_samplers, 0);
    
    debugline_pipeline = rhi_graphics_pipeline_build(create_info);
}

destroy_debugline_pipeline :: () {
    rhi_graphics_pipeline_destroy(debugline_pipeline);
}

render_debug_lines :: (rg: *RenderGraph, view_data: *RenderViewData, color_image_view: RDGResourceViewHandle) {
    if lines_to_draw.count == 0 then return;

    Pass_Data :: struct {
        view_data: *RenderViewData;
        lines: [..] Debug_Line;
        color_image: RDGResourceViewHandle;
    }

    pass_data := rdg_allocate_pass_data(rg, Pass_Data);
    pass_data.view_data = view_data;
    pass_data.color_image = color_image_view;
    pass_data.lines = flatten(lines_to_draw,, rdg_frame_allocator(rg));

    for * lines_to_draw {
        it.lifetime -= g_time.delta_time;
        if it.lifetime <= 0 {
            remove it;
        }
    }

    pass_usage_descs := RDGResourceUsageDesc.[
        .{color_image_view, .{resource_state = .WRITE_COLOR_ATTACHMENT}, .{}},
    ];

    rdg_add_pass(rg, "Debug Lines", .GRAPHICS, pass_usage_descs, pass_data, (cmd_list: *RHICmdList, pass_data_ptr: *void) {
        pass_data := cast(*Pass_Data) pass_data_ptr;
        view_data := pass_data.view_data;

        vertex_dst, vertex_offset := rhi_allocate(view_data.vertex_buffer_allocator, size_of(Vertex3D), size_of(Vertex3D) * pass_data.lines.count * 2);
        assert(vertex_offset != -1);
        {
            current_vertex := cast(*Vertex3D) vertex_dst;
            for pass_data.lines {
                current_vertex.* = it.a;
                current_vertex += 1;
                current_vertex.* = it.b;
                current_vertex += 1;
            }
        }

        color_desc := RHIColorAttachmentDesc.{
            image_view = rdg_get_image_view(pass_data.color_image),
            load_op = .LOAD,
            store_op = .STORE,
        };

        render_rect := RHIRect.{ .{0, 0}, .{view_data.scene_texture_size.width, view_data.scene_texture_size.height}};

        rhi_cmd_begin_renderpass(cmd_list, .[color_desc], null, render_rect, false);
        {
            viewport := RHIViewport.{ 0, 0, cast(float) view_data.scene_texture_size.width, cast(float) view_data.scene_texture_size.height, 0., 1.};
            scissor := RHIRect.{.{0, 0}, .{view_data.scene_texture_size.width, view_data.scene_texture_size.height}};

            rhi_cmd_set_viewport(cmd_list, 0, .[viewport]);
            rhi_cmd_set_scissor(cmd_list, 0, .[scissor]);

            push_consts: Debug_Line_Push_Consts;

            // I can't really understand why the regular camera projection is not projecting properly so fuck it and just use this.
            // this is debug code anyways.
            aspect := g_window_width.(float) / g_window_height.(float);
            view := look_at(main_camera.position, main_camera.look_at_pos, Iso_Up);
            proj := make_projection_matrix(radians(main_camera.fov), aspect, 0.01, 1000000.);

            push_consts.view_proj = proj * view;
            push_consts.camera_position = pass_data.view_data.camera_pos;

            rhi_cmd_bind_pipeline(cmd_list, debugline_pipeline);

            rhi_cmd_bind_vertex_buffers(cmd_list, 0, .[view_data.vertex_buffer_allocator.buffer], .[xx vertex_offset]);

            rhi_cmd_push_constants(cmd_list, debugline_pipeline, .VERTEX_BIT | .PIXEL_BIT, 0, size_of(Debug_Line_Push_Consts), *push_consts);
            rhi_cmd_draw(cmd_list, pass_data.lines.count.(u32) * 2, 1, 0, 0);
        }
        rhi_cmd_end_renderpass(cmd_list);
    });
}

Vertex3D :: struct {
    pos: Vector3;
    color: Vector3;
}

Debug_Line_Push_Consts :: struct {
    view_proj: Matrix4;
    camera_position: Vector3;
}

lines_to_draw: Xar(Debug_Line);

debugline_pipeline: RHIGraphicsPipeline;