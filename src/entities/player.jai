Player :: struct {
    #insert #run as_base_entity(entities_per_bucket = 4);

    sprite: Sprite;
    point_light: Point_Light;
    velocity: Velocity;
    move_input: Move_Input;
}

//TODO[roey] this will not work with mutliplayer no concept of local player yet
MovePlayerUp :: (world: *World, key_state: Key_Current_State) {
    for each_entity_with(world, Move_Input) {
        _move_input.y +=1;
    }
} @RegisterInputAction

MovePlayerDown :: (world: *World, key_state: Key_Current_State) {
   for each_entity_with(world, Move_Input) {
        _move_input.y -= 1;
    }
} @RegisterInputAction

MovePlayerLeft :: (world: *World, key_state: Key_Current_State) {
    for each_entity_with(world, Move_Input) {
        _move_input.x -= 1;
    }
} @RegisterInputAction

MovePlayerRight :: (world: *World, key_state: Key_Current_State) {
    for each_entity_with(world, Move_Input) {
        _move_input.x += 1;
    }
} @RegisterInputAction

Attack :: (world: *World, key_state: Key_Current_State) {
} @RegisterInputAction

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
