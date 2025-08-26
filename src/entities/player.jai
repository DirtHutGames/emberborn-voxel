Player :: struct {
    #insert #run as_base_entity(entities_per_bucket = 4);

    sprite: Sprite;
    point_light: Point_Light;
    velocity: Velocity;
    move_input: Move_Input;
}


update_player_movements :: (world: *World) {
    PLAYER_MOVEMENT_SPEED :: 10.; 

    for player : world.by_type._Player {
        // normalize the dx vector so that moving diagonally isn't faster.
        if length(player.move_input) > 1 {
            player.move_input.value = unit_vector(player.move_input);
        }
        player.velocity.value = player.move_input.value * PLAYER_MOVEMENT_SPEED;

        // reset the move input for the next frame
        player.move_input = .{.{0, 0}};
    }
}