client_event_loop :: () {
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

        if now > g_client.next_time_sync_at {
            time_sync_request();
        }

        update_server_clock_estimate();

        if g_client.next_time_sync_index < TIME_SYNCS_NEEDED_TO_SETTLE then continue;

        check_shader_hotreloading();
        rendering_begin_frame();
        ImGui.NewFrame();

        exists, most_recent_tick := most_recent_snapshot_tick();
        // We expect that there is always a most-recent snapshot because the client receives a snapshot immediately after connection
        // and simulation does not begin until we have received TIME_SYNCS_NEEDED_TO_SETTLE updates from the server.
        if ensure(exists) {
            // Rendered game state is always INTERP_BUFFER behind the most recent received snapshot from the server.
            // this allows us to interpolate between the rendered frame and the INTERP_BUFFER next snapshots.
            while g_time.current_rendered_tick < (most_recent_tick - INTERP_BUFFER) {
                FrameMarkStart("Client::Simulate");
                defer FrameMarkEnd("Client::Simulate");
                defer g_time.current_rendered_tick += 1;

                current_snapshot := table_find_pointer(*g_client.server_snapshots, g_time.current_rendered_tick);

                // the current snapshot may be missing if we dropped snapshot packets.
                if current_snapshot {
                    apply_snapshot(*g_world, current_snapshot);

                    // #TODO: We don't need to reset interp timer if we calcualte it correctly in the interp function
                    g_client.interp_timer = 0.;

                    // clear out any older snapshots which are no longer needed for rendering or validation:
                    // #TODO: maybe at some point in the future if we need to resimulate stuff on the client we should keep
                    //  a larger buffer of snapshots around.
                    oldest_tick_to_keep := current_snapshot.tick;

                    oldest_exists, oldest_tick := least_recent_snapshot_tick();
                    while oldest_exists && oldest_tick < oldest_tick_to_keep {
                        _, oldest_snapshot := table_remove(*g_client.server_snapshots, oldest_tick);
                        free_snapshot(*oldest_snapshot);
                        oldest_exists, oldest_tick = least_recent_snapshot_tick();
                    }
                }
            }
        }

        // predict fixed ticks until the expected current server time:
        expected_server_tick := get_fixed_ticks_from_time(g_time.smooth_server_time);
        while g_time.current_fixed_tick < expected_server_tick {
            defer g_time.current_fixed_tick += 1;

            execute(*g_world, .FIXED_TICK);
        }

        // interpolation:
        {
            scoped_temp_alloc(frame_arena());
            states: [..] *State_Snapshot;
            array_arena(*states, frame_arena());

            for 0..INTERP_BUFFER {
                tick: s32 = cast(s32) g_time.current_rendered_tick + xx it;
                assert(tick > 0);
                snapshot := table_find_pointer(*g_client.server_snapshots, cast(Tick) tick);
                if snapshot then array_add(*states, snapshot);
            }

            if states.count >= 2 {
                if states.count != (INTERP_BUFFER + 1) {
                    log_warning("Missing snapshot in interpolation buffer (expected %, actual %). Interpolation proceeding with reduced accuracy...", INTERP_BUFFER + 1, states.count);
                }
                interp_period := (states[states.count-1].tick - states[0].tick) * g_time.FIXED_TIME_STEP;
                interp_alpha := clamp(g_client.interp_timer / interp_period, 0, 1);
                apply_visual_interpolation(*g_world, states, interp_alpha);
            } else if INTERP_BUFFER != 0 {
                log_warning("Failed to apply visual interpolation for tick %. Not enough future snapshots received.", g_time.current_rendered_tick);
                for state : states {
                    log_warning("    Tick(%)", state.tick);
                }
            }

            g_client.interp_timer += g_time.delta_time;
        }

        tick(*g_world);

        rendering_end_frame();

        reset(scratch_arena);
        reset_temporary_storage();
    }
} @NoProfile

