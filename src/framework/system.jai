System_Flags :: enum_flags {
    NONE        :: 0;
    // System should only ever run on the server
    SERVER_ONLY :: 1 << 1;
    // System should only ever run on the client
    CLIENT_ONLY :: 1 << 2;
    // System should only ever run on the remote clients
    REMOTE_CLIENT_ONLY :: 1 << 3;
    // System should run on the server but results are predicted client-side.
    PREDICTED   :: 1 << 4;
}

System_Phase :: enum_flags {
    FIXED_TICK  :: 0;
    TICK        :: 1;
}

System_Proc :: #type (world: *World) -> ();

System :: struct {
    proc:   System_Proc;
    flags:  System_Flags;
}

System_Schedule :: struct {
    PERF_WINDOW :: 64;
    all: Xar(System);
    perf_counters: [PERF_WINDOW] float;
}

Systems :: struct {
    phases: [#run enum_highest_value(System_Phase) + 1] System_Schedule;
    arena: *Arena;
}

register :: (world: *World, proc: System_Proc, phase: System_Phase, flags: System_Flags = .NONE) {
    assert(proc != null);
    if !world.systems.arena then world.systems.arena = make_arena("Systems");

    world.systems.phases[phase].all.allocator = arena_allocator(world.systems.arena);

    xar_add(*world.systems.phases[phase].all, System.{
        proc = proc,
        flags = flags,
    });
}

execute :: (world: *World, $phase: System_Phase) {
    ZoneScoped(#run tprint("Phase::%", phase));

    start := seconds_since_init();
    context.timestep = ifx phase == .FIXED_TICK then g_time.FIXED_TIME_STEP else g_time.delta_time;
    for world.systems.phases[phase].all {
        if test_flag_bit(it.flags, .SERVER_ONLY) && !g_is_server {
            continue;
        }

        // only the server can ever be a local client, thus the server should never run REMOTE_CLIENT_ONLY
        if test_flag_bit(it.flags, .REMOTE_CLIENT_ONLY) && g_is_server {
            continue;
        }

        // #TODO: for now, the server is always a client. at some point this needs to be re-enabled
        //  when the server is not necessarily a client.
        //if test_flag_bit(it.flags, .CLIENT_ONLY) && !g_is_client {
        //    continue;
        //}
        disable_prediction := true;
        if test_flag_bit(it.flags, .PREDICTED) && (g_is_client && disable_prediction) {
            continue;
        }

        it.proc(world);
    }
    perf_counter := seconds_since_init() - start;
    tick := ifx phase == .FIXED_TICK then g_time.current_fixed_tick else g_time.current_tick;
    world.systems.phases[phase].perf_counters[tick % System_Schedule.PERF_WINDOW] = cast(float) perf_counter * 1000.;
} @NoProfile
