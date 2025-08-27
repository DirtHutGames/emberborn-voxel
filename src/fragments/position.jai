Position :: struct {
    #as using value: Vector2;
}

update_positions_based_on_velocity :: (world: *World) {
    for each_entity_with(world, Position, Velocity) {
        _position.value += _velocity.value * g_time.FIXED_TIME_STEP;
    }
}
