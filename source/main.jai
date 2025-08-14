
// #todo: change how client vs. server is defined.
g_is_server: bool = true;
g_is_client: bool = true;

main :: () {
    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    working_dir := (tprint("%/../..", path_strip_filename(get_path_of_running_executable())));
    set_working_directory(working_dir);

    log_init();

    p1 := spawn_entity(*entity_manager, Player);
    p1.name = "Player1";
    p1.sprite = .{ "assets/player_character1.png", null, .{2.3, 2.3}, 0, 4, 0 };

    if g_is_server {
        net_init_server();
    }
    if g_is_client {
        net_init_client();
    }

    window_system_init();
    imgui_init();
    rendering_init();

    load_all_assets();

    event_loop();

    rendering_shutdown();
    imgui_shutdown();
    window_system_shutdown();

    if g_is_client {
        net_deinit_client();
    }
    if g_is_server {
        net_deinit_server();
    }
}

event_loop :: () {
    last_time := seconds_since_init();

    while true {
        defer g_time.current_tick += 1;

        now := seconds_since_init();
        g_time.delta_time = cast(float) (now - last_time);
        last_time = now;

        hal_input_update();
        window_system_update();

        if g_should_exit {
            break;
        }

        if g_is_server {
            net_pump_server_events();
        }
        if g_is_client {
            net_pump_client_events();
        }


        rendering_begin_frame();
        ImGui.NewFrame();

        expected_tick := get_fixed_ticks_from_time(xx seconds_since_init());
        while g_time.current_fixed_tick < expected_tick {
            defer g_time.current_fixed_tick += 1;

            fixed_tick();
        }

        tick();


        rendering_end_frame();

        reset_temporary_storage();
    }
}

fixed_tick :: () {

}

tick :: () {
    cam: Camera;
    camera_pos: Position;

    PIXELS_PER_METER :: 64;
    compute_screen_projection :: () -> Matrix4 {
        scaled_window_half_width := (cast(float) g_window_width / 2.) / (PIXELS_PER_METER);
        scaled_window_half_height := (cast(float) g_window_height / 2.) / (PIXELS_PER_METER);
        return orthographic_projection_matrix(-scaled_window_half_width, scaled_window_half_width, -scaled_window_half_height, scaled_window_half_height, -1, 1);
    }

    cam.projection = compute_screen_projection();

    ImGui.ShowDemoWindow();

    render_scene(cam.projection, camera_pos);
}

g_should_exit: bool;

#load "utils.jai";
#load "byte_buffer.jai";

#load "logging.jai";
#load "time.jai";

#load "entity_data.jai";
#load "entity.jai";
#load "entity_iterators.jai";

#load "networking.jai";

#load "assets.jai";

#load "hal/hal_input.jai";
#load "hal/hal_window.jai";
#load "rendering/rendering.jai";
#load "imgui.jai";

#import "Basic";
#import "Hash_Table";
#import "String";
#import "System";
#import "raddbg_markup";
