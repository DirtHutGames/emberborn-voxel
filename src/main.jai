
PIXELS_PER_METER :: 64;

// #todo: move camera somewhere else
main_camera: Entity_Handle(Camera);

g_world: World;

ExitGame :: (world: *World, key_state: Key_Current_State) {
    g_should_exit = true;
} @RegisterInputAction

main :: () {
    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    working_dir := (tprint("%/../..", path_strip_filename(get_path_of_running_executable())));
    set_working_directory(working_dir);

    log_init();

    parse_cmd_line();
    register_all_input_actions(*global_key_map);
    success := load_key_mappings_from_file("config/keymap.txt");
    assert(success);
    log("Successfully loaded key mappings");

    networking_init();

    window_system_init();
    imgui_init();
    rendering_init();

    load_all_assets();

    if g_is_server {
        spawn_player(*g_world, 0);
    }

    main_camera = spawn_entity(*g_world, Camera);
    // #todo: figure out a clean way to attach the camera to the local player
    //main_camera.entity_to_track = make_dynamic(player);

    register_systems(*g_world);

    event_loop();

    rendering_shutdown();
    imgui_shutdown();
    window_system_shutdown();

    networking_deinit();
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
        queue_keymap_actions(*g_world);

        if g_should_exit {
            break;
        }

        networking_pump_events();

        rendering_begin_frame();
        ImGui.NewFrame();

        expected_tick := get_fixed_ticks_from_time(xx seconds_since_init());
        while g_time.current_fixed_tick < expected_tick {
            defer g_time.current_fixed_tick += 1;

            execute(*g_world, .FIXED_TICK);
            if g_is_server {
                current_snapshot := current_snapshot_on_server();
                free_snapshot(current_snapshot);

                current_snapshot.* = create_snapshot(*g_world);
                snap_packet := to_packet(current_snapshot,, temp);

                server_broadcast(*snap_packet);
            }
            g_time.fixed_tick_alpha = 0.;
        }

        tick(*g_world);

        g_time.fixed_tick_alpha += g_time.delta_time / g_time.FIXED_TIME_STEP;

        rendering_end_frame();

        reset_temporary_storage();
    }
}

register_systems :: (world: *World) {
    register(world, process_keymap_actions,             .FIXED_TICK);
    register(world, send_player_input,                  .FIXED_TICK, .REMOTE_CLIENT_ONLY);
    register(world, update_player_movements,            .FIXED_TICK, .SERVER_ONLY);
    register(world, update_positions_based_on_velocity, .FIXED_TICK, .PREDICTED);
    register(world, reset_player_movements,             .FIXED_TICK);


    register(world, update_camera_positions,    .TICK, .CLIENT_ONLY);
    register(world, render_scene,               .TICK, .CLIENT_ONLY);
}

tick :: (world: *World) {
    // #todo: move this code into systems?
    if g_window_resized_this_frame {
        main_camera.projection = compute_screen_projection();
    }

    for entity : world.entities.all {
        if entity.replication.controlled_by == g_client.client_id {
            if entity.type == Player {
                g_local_player = make_handle(entity, Player);
            }
        }
    }

    execute(world, .TICK);
}

g_should_exit: bool;

#load "logging.jai";
#load "time.jai";
#load "args.jai";
#load "input.jai";

#load "utils.jai";
#load "math/math.jai";

#load "serialization/byte_buffer.jai";

#load "core/entity_array.jai";
#load "core/entity.jai";
#load "core/entity_iterators.jai";
#load "core/fragment_iterators.jai";
#load "core/world.jai";
#load "core/replication.jai";
#load "core/system.jai";

#load "fragments/name.jai";
#load "fragments/position.jai";
#load "fragments/sprite.jai";
#load "fragments/move_input.jai";
#load "fragments/velocity.jai";

#load "entities/camera.jai";
#load "entities/player.jai";
#load "entities/lights.jai";

#load "attributes/attribute_types.jai";
#load "attributes/attribute.jai";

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
#import "Command_Line";
#import "raddbg_markup";
