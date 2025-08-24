
// #todo: change how client vs. server is defined.
g_is_server: bool = true;
g_is_client: bool = true;

PIXELS_PER_METER :: 64;

// #todo: move camera somewhere else
main_camera: *Camera = null;

g_world: World;

main :: () {
    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    working_dir := (tprint("%/../..", path_strip_filename(get_path_of_running_executable())));
    set_working_directory(working_dir);

    log_init();

    player := spawn_entity(*g_world, Player);
    player.name = "Player1";
    player.sprite = .{ "assets/player_character1.png", null, .{2.3, 2.3}, 0, 4, 0 };
    player.point_light = .{ intensity = 1., color = .{ 255. / 255., 197. / 255., 143. / 255. }, radius = 20. };

    main_camera = spawn_entity(*g_world, Camera);
    main_camera.entity_to_track = make_dynamic_handle(player);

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

            fixed_tick(*g_world);
        }

        tick(*g_world);


        rendering_end_frame();

        reset_temporary_storage();
    }
}

fixed_tick :: (world: *World) {

}

tick :: (world: *World) {
    if g_window_resized_this_frame {
        main_camera.projection = compute_screen_projection();
    }
    update_camera_positions(world);

    ImGui.ShowDemoWindow();

    render_scene(world, main_camera.projection, main_camera.position);
}

g_should_exit: bool;

#load "logging.jai";
#load "time.jai";

#load "utils.jai";
#load "math/math.jai";

#load "serialization/byte_buffer.jai";

#load "core/entity.jai";
#load "core/entity_iterators.jai";
#load "core/world.jai";

#load "fragments/name.jai";
#load "fragments/position.jai";
#load "fragments/sprite.jai";

#load "entities/camera.jai";
#load "entities/player.jai";
#load "entities/lights.jai";

#load "networking/networking.jai";

#load "assets/assets.jai";

#load "hal/hal_input.jai";
#load "hal/hal_window.jai";
#load "rendering/rendering.jai";

#load "ui/imgui.jai";

#import "Basic";
#import "Hash_Table";
#import "String";
#import "System";
#import "raddbg_markup";
