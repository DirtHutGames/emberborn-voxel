Tick :: #type,distinct u32;
TICK_MAX : Tick : U32_MAX;


Time :: struct {
    FIXED_TICK_RATE :: 32;
    FIXED_TIME_STEP :: 1. / FIXED_TICK_RATE;

    current_tick: Tick;
    current_fixed_tick: Tick;

    delta_time: float;

    local_tick_offset: Tick;

    smooth_server_time: float64;

    // the tick currently rendered by the client (before interpolation)
    current_rendered_tick: Tick;
}

g_time: Time;

get_fixed_ticks_from_time :: (time: float64) -> Tick {
    return xx floor(time * g_time.FIXED_TICK_RATE) + g_time.local_tick_offset;
}

get_time_from_ticks :: (tick: Tick) -> float64 {
    return tick * g_time.FIXED_TIME_STEP;
}

update_server_clock_estimate :: () {
    SMOOTHING_FACTOR :: 0.3;

    estimated_server_time := g_client.last_known_server_time + (seconds_since_init() - g_client.last_received_server_time_at) + g_client.average_rtt / 2.;
    diff := estimated_server_time - g_time.smooth_server_time;

    if diff > 0.1 {
        g_time.smooth_server_time = estimated_server_time;
        log_warning("Smooth server clock fell too far behind. Snapping forward... (%s)", diff);
    } else if estimated_server_time > g_time.smooth_server_time {
        g_time.smooth_server_time += g_time.delta_time * (1 + SMOOTHING_FACTOR);
    } else if estimated_server_time < g_time.smooth_server_time {
        g_time.smooth_server_time += g_time.delta_time * (1 - SMOOTHING_FACTOR);
    }
}
