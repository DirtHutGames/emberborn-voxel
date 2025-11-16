server_event_loop :: () {
    last_time := seconds_since_init();

    while true {
        FrameMark();
        defer g_time.current_tick += 1;

        now := seconds_since_init();
        g_time.delta_time = cast(float) (now - last_time);
        last_time = now;

        reset_frame_arena();

        hal_input_update();
        window_system_update();
        queue_keymap_actions(*g_world);

        if g_should_exit {
            break;
        }

        networking_pump_events();

        check_shader_hotreloading();
        rendering_begin_frame();
        ImGui.NewFrame();

        expected_tick := get_fixed_ticks_from_time(now);
        while g_time.current_fixed_tick < expected_tick {
            FrameMarkStart("Server::Simulate");
            defer FrameMarkEnd("Server::Simulate");
            defer g_time.current_fixed_tick += 1;

            execute(*g_world, .FIXED_TICK);
            if g_is_server {
                current_snapshot := current_snapshot_on_server();
                free_snapshot(current_snapshot);

                current_snapshot.* = create_snapshot(*g_world);
                snap_packet := to_packet(current_snapshot,, temp);

                server_broadcast(*snap_packet);
            }
        }

        tick(*g_world);

        reset(scratch_arena);
        rendering_end_frame();

        reset_temporary_storage();
    }
} @NoProfile

