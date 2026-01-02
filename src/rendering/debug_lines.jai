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


init_debugline_pipeline :: () {
    blend_desc := Gpu_Blend_Desc.{};
    pass_desc := Gpu_Raster_Desc.{
        topology = .LINE_LIST,
        color_targets = .[.{ format = .B8G8R8A8_UNORM }],
        blend_state = *blend_desc,
    };

    success_vertex, vertex_spv := compile_shader("assets/shaders/source/debug_line_vs.slang");
    success_pixel, pixel_spv := compile_shader("assets/shaders/source/debug_line_ps.slang");
    assert(success_vertex && success_pixel);

    debugline_pipeline = gpu_create_graphics_pipeline(vertex_spv, pixel_spv, pass_desc);
}

destroy_debugline_pipeline :: () {
    gpu_free_pipeline(debugline_pipeline);
}

render_debug_lines :: (cmd_buff: Gpu_Command_Buffer, view_data: *RenderViewData, color_image_view: Gpu_Texture_View) {
    if lines_to_draw.count == 0 then return;

    vertex_cpu, vertex_gpu := gpu_arena_alloc(view_data.vertex_buffer_allocator, size_of(Vertex3D) * lines_to_draw.count * 2);
    current_vertex := cast(*Vertex3D) vertex_cpu;
    for lines_to_draw {
        current_vertex.* = it.a;
        current_vertex += 1;
        current_vertex.* = it.b;
        current_vertex += 1;
    }

    render_pass_desc := Gpu_Render_Pass_Desc.{
        color_targets = .[.{
            view = color_image_view,
            load_op = .LOAD,
            store_op = .STORE,
        }]
    };
    gpu_begin_render_pass(cmd_buff, render_pass_desc);
    gpu_set_depth_stencil_state(cmd_buff, .{ depth_test = .NEVER });

    gpu_set_pipeline(cmd_buff, debugline_pipeline);

    // I can't really understand why the regular camera projection is not projecting properly so fuck it and just use this.
    // this is debug code anyways.
    aspect := g_window_width.(float) / g_window_height.(float);
    view := look_at(main_camera.position, main_camera.look_at_pos, Iso_Up);
    proj := make_projection_matrix(radians(main_camera.fov), aspect, 0.01, 1000000.);

    params_cpu, params_gpu := gpu_arena_alloc(view_data.constant_buffer_allocator, Debug_Line_Params);
    params_cpu.vertices = vertex_gpu;
    params_cpu.view_proj = proj * view;
    params_cpu.camera_position = view_data.camera_pos;

    gpu_draw_instanced(cmd_buff, params_gpu, 0, lines_to_draw.count.(u32), 1);

    gpu_end_render_pass(cmd_buff);

    for * lines_to_draw {
        it.lifetime -= g_time.delta_time;
        if it.lifetime <= 0 {
            remove it;
        }
    }
}

Vertex3D :: struct {
    pos: Vector3;
    color: Vector3;
}

Debug_Line_Params :: struct {
    vertices: Gpu_Ptr;

    view_proj: Matrix4;
    camera_position: Vector3;
}

lines_to_draw: Xar(Debug_Line);

debugline_pipeline: Gpu_Pipeline;
