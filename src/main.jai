
PIXELS_PER_METER :: 64;

// #todo: move camera somewhere else
main_camera: Entity_Handle(Camera);

g_world: World;

//TODO[roey] this will not work with mutliplayer no concept of local player yet
MovePlayerUp :: (key_state: Key_Current_State) {
    for each_entity_with(*g_world, Move_Input) {
        _move_input.y +=1;  
    }
} @RegisterInputAction

MovePlayerDown :: (key_state: Key_Current_State) {
   for each_entity_with(*g_world, Move_Input) {
        _move_input.y -= 1;
    }
} @RegisterInputAction

MovePlayerLeft :: (key_state: Key_Current_State) {
    for each_entity_with(*g_world, Move_Input) {
        _move_input.x -= 1;
    }
} @RegisterInputAction

MovePlayerRight :: (key_state: Key_Current_State) {
    for each_entity_with(*g_world, Move_Input) {
        _move_input.x += 1;
    }
} @RegisterInputAction

Attack :: (key_state: Key_Current_State) {
} @RegisterInputAction

ExitGame :: (key_state: Key_Current_State) {
    g_should_exit = true;
} @RegisterInputAction

main :: () {
    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    working_dir := (tprint("%/../..", path_strip_filename(get_path_of_running_executable())));
    set_working_directory(working_dir);

    log_init();

    parse_cmd_line();
    register_all_input_actions(*global_key_map);
    success := load_key_mappings_from_file("keymap");
    assert(success);
    log("Successfully loaded key mappings");


    player := spawn_entity(*g_world, Player);
    player.name = "Player1";
    player.sprite = .{ "assets/player_character1.png", null, .{2.3, 2.3}, 0, 4, 0 };
    player.point_light = .{ intensity = 1., color = .{ 255. / 255., 197. / 255., 143. / 255. }, radius = 20. };

    main_camera = spawn_entity(*g_world, Camera);
    main_camera.entity_to_track = make_dynamic(player);

    networking_init();

    window_system_init();
    imgui_init();
    rendering_init();

    load_all_assets();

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

        update_keymap_actions();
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
            create_snapshot(*g_world);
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
    update_player_movements(world);
    update_positions_based_on_velocity(world);

    ImGui.ShowDemoWindow();

    render_scene(world, main_camera.projection, main_camera.position);
}

g_should_exit: bool;

#load "logging.jai";
#load "time.jai";
#load "args.jai";
#load "input.jai";

#load "utils.jai";
#load "math/math.jai";

#load "serialization/byte_buffer.jai";

#load "core/entity.jai";
#load "core/entity_iterators.jai";
#load "core/world.jai";

#load "fragments/name.jai";
#load "fragments/position.jai";
#load "fragments/sprite.jai";
#load "fragments/move_input.jai";
#load "fragments/velocity.jai";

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
#import "Command_Line";
#import "raddbg_markup";
