
PIXELS_PER_METER :: 64;

// #todo: move camera somewhere else
main_camera: Entity_Handle(Camera);

g_world: World;

ExitGame :: (world: *World, key_state: Key_Current_State) {
    g_should_exit = true;
} @RegisterInputAction

#add_context timestep: float;

main :: () {
    // Query CPU support flags.
    {
        #import "Machine_X64";
        cpu_info := get_cpu_info();
        USE_AVX512 = check_feature(cpu_info.feature_leaves, .AVX512F | .AVX512DQ | .AVX512BW);
        USE_AVX2 = check_feature(cpu_info.feature_leaves, .AVX2);
    }
    init_allocators();

    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    {
        push_scoped_temp_alloc(scratch_arena);
        working_dir := (sprint("%/../..", path_strip_filename(get_path_of_running_executable())));
        set_working_directory(working_dir);
    }

    log_init();
    {
        log("SIMD feature flags:");
        log("\tAVX2: %", USE_AVX2);
        log("\tAVX512: %", USE_AVX512);
    }

    parse_cmd_line();
    register_all_input_actions(*global_key_map);
    success := load_key_mappings_from_file("config/keymap.txt");
    assert(success);
    log("Successfully loaded key mappings");

    networking_init();

    window_system_init();
    imgui_init();
    shader_watcher_init();
    rendering_init();
    physics_init();
    simulation_init();

    load_all_assets();

    main_camera = spawn_entity(*g_world, Camera);
    main_camera.tracking_offset = -Iso_Forward * 60 + Iso_Up * 100;

    generate_test_level(*g_world);

    if g_is_server {
        player := spawn_player(*g_world, 0);
        // #todo: figure out a clean way to attach the camera to the local player
        main_camera.entity_to_track = make_dynamic(player);
    }


    register_systems(*g_world);

    if g_is_server {
        server_event_loop();
    } else {
        client_event_loop();
    }


    for each_entity_with(*g_world, Voxel_Volume) {
        destroy_resources(it._Voxel_Volume);
    }

    simulation_shutdown();
    physics_shutdown();
    rendering_shutdown();
    imgui_shutdown();
    window_system_shutdown();

    networking_deinit();
} @NoProfile


register_systems :: (world: *World) {
    register(world, process_keymap_actions,             .FIXED_TICK);
    register(world, send_player_input,                  .FIXED_TICK, .REMOTE_CLIENT_ONLY);
    register(world, update_player_movements,            .FIXED_TICK, .SERVER_ONLY);
    register(world, execute_voxel_simulation,           .FIXED_TICK, .SERVER_ONLY);
    register(world, apply_gravity,                      .FIXED_TICK, .SERVER_ONLY);
    register(world, update_positions_based_on_velocity, .FIXED_TICK, .PREDICTED);
    register(world, reset_player_movements,             .FIXED_TICK);
    register(world, physics_step,                       .FIXED_TICK, .SERVER_ONLY);
    //register(world, spawn_enemy_nearby,                 .FIXED_TICK, .SERVER_ONLY);
    register(world, build_stuff,                        .FIXED_TICK, .SERVER_ONLY);

    // MUST BE THE LAST THING
    register(world, update_dirty_bricks,        .FIXED_TICK);


    register(world, update_camera_follows,      .TICK, .CLIENT_ONLY);
    register(world, render_debug_ui,            .TICK, .CLIENT_ONLY);
    register(world, debug_draw_collisions,      .TICK, .CLIENT_ONLY);
    register(world, render_scene,               .TICK, .CLIENT_ONLY);

}

tick :: (world: *World) {
    // #todo: move this code into systems?
    if g_window_resized_this_frame {
        recompute_camera_projection(main_camera.entity);
    }

    for entity : world.entities.all {
        if entity.replication.controlled_by == g_client.client_id {
            if entity.type == Player {
                g_local_player = make_handle(entity, Player);
                main_camera.entity_to_track = make_dynamic(g_local_player);
            }
        }
    }

    execute(world, .TICK);
}

g_should_exit: bool;

#load "allocators/arena.jai";
#load "allocators/allocators.jai";
#load "containers/xar.jai";
#load "containers/handle_manager.jai";
#load "logging.jai";
#load "time.jai";
#load "args.jai";
#load "input.jai";

#load "server_loop.jai";
#load "client_loop.jai";

#load "utils.jai";
#load "math/math.jai";

#load "serialization/byte_buffer.jai";

#load "framework/entity_array.jai";
#load "framework/entity.jai";
#load "framework/entity_iterators.jai";
#load "framework/entity_views.jai";
#load "framework/world.jai";
#load "framework/replication.jai";
#load "framework/system.jai";

#load "fragments/name.jai";
#load "fragments/position.jai";
#load "fragments/rotation.jai";
#load "fragments/sprite.jai";
#load "fragments/move_input.jai";
#load "fragments/velocity.jai";
#load "fragments/physics.jai";

#load "entities/camera.jai";
#load "entities/player.jai";
#load "entities/lights.jai";
#load "entities/voxel_entity.jai";
#load "entities/simulated_volume.jai";
#load "entities/enemy.jai";

#load "voxel/voxel_volume.jai";
#load "voxel/voxel_edit.jai";
#load "voxel/vox_import.jai";

#load "physics/aabb_tree.jai";
#load "physics/collision.jai";

#load "levels/world_gen.jai";

#load "attributes/attribute_types.jai";
#load "attributes/attribute.jai";

#load "networking/networking.jai";

#load "assets/assets.jai";

#load "hal/hal_input.jai";
#load "hal/hal_window.jai";
#load "rendering/rendering.jai";

#load "ui/imgui.jai";

#load "debug_ui/debug_ui.jai";
#load "debug_views.jai";

#import "Basic";
#import "Hash_Table";
#import "String";
#import "System";
#import "Command_Line";
#import "raddbg_markup";
#import "Random";
#import "tracy";
#import "Thread";
