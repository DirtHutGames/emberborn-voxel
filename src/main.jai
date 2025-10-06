
PIXELS_PER_METER :: 64;

// #todo: move camera somewhere else
main_camera: Entity_Handle(Camera);

g_world: World;

ExitGame :: (world: *World, key_state: Key_Current_State) {
    g_should_exit = true;
} @RegisterInputAction

main :: () {
    init_allocators();

    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    {
        push_scoped_temp_alloc(scratch_arena);
        working_dir := (sprint("%/../..", path_strip_filename(get_path_of_running_executable())));
        set_working_directory(working_dir);
    }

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

    if g_is_server {
        server_event_loop();
    } else {
        client_event_loop();
    }

    rendering_shutdown();
    imgui_shutdown();
    window_system_shutdown();

    networking_deinit();
}

register_systems :: (world: *World) {
    register(world, process_keymap_actions,             .FIXED_TICK);
    register(world, send_player_input,                  .FIXED_TICK, .REMOTE_CLIENT_ONLY);
    register(world, update_player_movements,            .FIXED_TICK, .SERVER_ONLY);
    register(world, update_positions_based_on_velocity, .FIXED_TICK, .PREDICTED);
    register(world, reset_player_movements,             .FIXED_TICK);


    register(world, update_camera_positions,    .TICK, .CLIENT_ONLY);
    register(world, render_debug_ui,            .TICK, .CLIENT_ONLY);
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

#load "allocators/arena.jai";
#load "allocators/allocators.jai";
#load "logging.jai";
#load "time.jai";
#load "args.jai";
#load "input.jai";

#load "server_loop.jai";
#load "client_loop.jai";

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

#load "debug_ui/debug_ui.jai";

#import "Basic";
#import "Hash_Table";
#import "String";
#import "System";
#import "Command_Line";
#import "raddbg_markup";
