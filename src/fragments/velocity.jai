Velocity :: struct {
    #as using value: Vector2;
}

update_positions_based_on_velocity :: (world: *World) {
    for each_entity_with(world, Position, Velocity) {
        it._Position.value += it._Velocity.value * g_time.FIXED_TIME_STEP;
    }
}
