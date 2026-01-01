#scope_export

// Copy over the sprite data required for rendering so we don't need to directly reference it
Sprite_Draw_Cmd :: struct {
    sheet: *SpriteSheet;

    sprite_index: u32;
    z_order: u16;

    position: Vector2;
    scale: Vector2;
}

rendering_init :: () -> bool {
    log("Initialized rendering systems...");
    result := gpu_init(.SHADER_INT64 | .SHADER_INT8,,global_allocator);
    assert(result == .SUCCESS);

    gpu_init_swapchain(get_native_window_handle(), #ifx OS == .WINDOWS then .WIN32 else .X11);

    init_rendering_resources();

    log("Rendering systems initialized successfully");
    return true;
}

rendering_shutdown :: () {
    destroy_rendering_resources();
    gpu_shutdown();

    log("Rendering systems shutdown successfully");
}

rendering_begin_frame :: () {
    if g_window_resized_this_frame {
        gpu_swapchain_resize();
        reset(*g_gbuffer);

        init(*g_gbuffer, Vector2u.{xx g_window_width,xx g_window_height});
    }
}

rendering_end_frame :: () {
    g_window_resized_this_frame = false;
}

DrawBucket :: struct {
    start: u64;
    count: u64;
    sprite_sheet: *SpriteSheet;
}


// generic rendering resources:

MAX_FRAMES_IN_FLIGHT :: 3;
constant_buffer_arenas: [MAX_FRAMES_IN_FLIGHT] Gpu_Arena;
vertex_buffer_arenas: [MAX_FRAMES_IN_FLIGHT] Gpu_Arena;
index_buffer_arenas: [MAX_FRAMES_IN_FLIGHT] Gpu_Arena;

imgui_font_texture: Gpu_Texture;
imgui_font_texture_view: Gpu_Texture_View;

RenderViewData :: struct {
    gbuffer: GBuffer;

    camera_proj: Matrix4;
    prev_camera_proj: Matrix4;
    camera_pos: Vector3;
    prev_camera_pos: Vector3;

    constant_buffer_allocator: *Gpu_Arena;
    vertex_buffer_allocator: *Gpu_Arena;
    index_buffer_allocator: *Gpu_Arena;
}

g_gbuffer: GBuffer;

render_scene :: (world: *World) {
    ImGui.Render();

    gpu_collect_garbage();

    result, swapchain_image := gpu_swapchain_acquire();
    if swapchain_image == 0 {
        return;
    }
    assert(result == .SUCCESS);

    view_proj, view_pos := main_camera.view_proj, main_camera.position;

    resource_index := gpu_frame_index();

    gpu_reset_arena(*constant_buffer_arenas[resource_index]);
    gpu_reset_arena(*vertex_buffer_arenas[resource_index]);
    gpu_reset_arena(*index_buffer_arenas[resource_index]);

    main_queue := gpu_get_queue(.MAIN, 0);
    cmd_buff: Gpu_Command_Buffer;
    result, cmd_buff = gpu_start_command_recording(main_queue);
    assert(result == .SUCCESS);

    view_data := init_view_data_for_frame(view_proj, view_pos, resource_index);

    for each_entity_with(world, Voxel_Volume) {
        sync_voxel_data(cmd_buff, *view_data, it._Voxel_Volume);
    }

    gpu_barrier(cmd_buff, .COMPUTE_SHADER, .COMPUTE_SHADER);

    clear(cmd_buff, view_data.gbuffer);
    gpu_clear_texture(cmd_buff, swapchain_image, .{_float = .[0, 0, 0, 1]});

    gpu_barrier(cmd_buff, .TRANSFER, .COMPUTE_SHADER);

    render_voxel_data(cmd_buff, *view_data, world);
    gpu_barrier(cmd_buff, .COMPUTE_SHADER, .COMPUTE_SHADER);

    dispatch_tonemapping(cmd_buff, *view_data, swapchain_image);
    gpu_barrier(cmd_buff, .COMPUTE_SHADER, .COLOR_ATTACHMENT_OUTPUT);

    render_debug_lines(cmd_buff, *view_data, swapchain_image);
    gpu_barrier(cmd_buff, .COLOR_ATTACHMENT_OUTPUT, .COLOR_ATTACHMENT_OUTPUT);

    render_imgui_pass(cmd_buff, *view_data, swapchain_image);

    gpu_submit_and_present(cmd_buff);
}

init_view_data_for_frame :: (view_proj: Matrix4, view_pos: Vector3, resource_index: u64) -> RenderViewData {
    view_data := RenderViewData.{
        gbuffer = g_gbuffer,
        constant_buffer_allocator = *constant_buffer_arenas[resource_index],
        vertex_buffer_allocator = *vertex_buffer_arenas[resource_index],
        index_buffer_allocator = *index_buffer_arenas[resource_index],

        camera_proj = view_proj,
        camera_pos = view_pos,
    };

    return view_data;
}

init_rendering_resources :: () {
    push_scoped_temp_alloc(scratch_arena);


    for 0..MAX_FRAMES_IN_FLIGHT-1 {
        constant_buffer_arenas[it] = gpu_make_arena(1024 * 1024 * 32);
        vertex_buffer_arenas[it] = gpu_make_arena(1024 * 1024 * 1024);
        index_buffer_arenas[it] = gpu_make_arena(1024 * 1024 * 4);
    }
    

    // imgui foint texture
    {
        io := ImGui.GetIO();

        pixels: *u8 = null;
        width: s32;
        height: s32;

        io.Fonts.GetTexDataAsRGBA32(io.Fonts, *pixels, *width, *height);
        upload_size: s64 = cast(s64)(width * height * 4);

        imgui_texture_desc := Gpu_Texture_Desc.{
            dimensions = .[xx width, xx height, 1],
            format = .R8G8B8A8_UNORM,
            usage = .TRANSFER_DST | .SAMPLED,
        };

        result:, imgui_font_texture = gpu_create_texture(imgui_texture_desc);
        assert(result == .SUCCESS);
        imgui_font_texture_view = gpu_texture_view(imgui_font_texture);

        staging_cpu, staging_gpu := gpu_malloc(upload_size);
        memcpy(staging_cpu, pixels, upload_size);

        queue := gpu_get_queue(.MAIN, 0);

        cmd_buff: Gpu_Command_Buffer;
        result, cmd_buff = gpu_start_command_recording(queue);
        assert(result == .SUCCESS);
        gpu_copy_to_texture(cmd_buff, imgui_font_texture, staging_gpu);
        gpu_enqueue_destroy(cmd_buff, staging_gpu);
        gpu_barrier(cmd_buff, .TRANSFER, .PIXEL_SHADER);

        gpu_submit(cmd_buff);

        // #todo: turn this into a unified texture upload and add a way to ensure they are ready for next frame.
        gpu_wait_idle();
        

        io.Fonts.TexID = cast(ImGui.ImTextureID)imgui_font_texture_view;
    }



    init_debugline_pipeline();
    init_voxel_update_pipeline();
    init_voxel_render_pipeline();
    init_tonemap_pipeline();
    init_imgui_pipeline();
}

destroy_rendering_resources :: () {
    gpu_wait_idle();

    reset(*g_gbuffer);


    gpu_free(imgui_font_texture);

    destroy_voxel_render_pipeline();
    destroy_voxel_update_pipeline();
    destroy_imgui_pipeline();
    destroy_tonemap_pipeline();
    destroy_debugline_pipeline();

    for 0..MAX_FRAMES_IN_FLIGHT-1 {
        gpu_free_arena(constant_buffer_arenas[it]);
        gpu_free_arena(vertex_buffer_arenas[it]);
        gpu_free_arena(index_buffer_arenas[it]);
    }
}

#scope_file

#import "sgpu"(VALIDATION = false, ENABLE_RENDER_CAPTURE = false);

#load "tonemap.jai";
#load "imgui_rendering.jai";
#load "gbuffer.jai";
#load "voxel/voxel_update.jai";
#load "voxel/voxel_rendering.jai";
#load "debug_lines.jai";

#if OS == .WINDOWS {
    #import "Windows";
}
