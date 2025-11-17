Velocity :: struct {
    #as using value: Vector3;
}

update_positions_based_on_velocity :: (world: *World) {
    for each_entity_with(world, Position, Velocity) {
        move_entity_by(it._entity, it._Velocity.value * g_time.FIXED_TIME_STEP);
    }
}
