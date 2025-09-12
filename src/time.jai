Tick :: #type,distinct u32;


Time :: struct {
    FIXED_TICK_RATE :: 16;
    FIXED_TIME_STEP :: 1. / FIXED_TICK_RATE;

    current_tick: Tick;
    current_fixed_tick: Tick;

    delta_time: float;
    fixed_tick_alpha: float;
}

g_time: Time;

get_fixed_ticks_from_time :: (time: float) -> Tick {
    return xx ceil(time * g_time.FIXED_TICK_RATE);
}
