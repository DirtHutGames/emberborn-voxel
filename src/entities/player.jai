Player :: struct {
    #insert #run as_base_entity(entities_per_bucket = 4);

    sprite: Sprite;
    point_light: Point_Light;
    velocity: Velocity;
    move_input: Move_Input;
    health: Health; @NoSync
}

g_local_player: Entity_Handle(Player);

MovePlayerUp :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.y += 1;
    }
} @RegisterInputAction

MovePlayerDown :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.y -= 1;
    }
} @RegisterInputAction

MovePlayerLeft :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.x -= 1;
    }
} @RegisterInputAction

MovePlayerRight :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.x += 1;
    }
} @RegisterInputAction

Attack :: (world: *World, key_state: Key_Current_State) {
} @RegisterInputAction

send_player_input :: (world: *World) {
    success, local_player := resolve(*g_local_player);
    if success {
        inputs: Player_Input_Packet;
        inputs.move_input = local_player.move_input;
        client_to_server(*inputs);
    }
}

update_player_movements :: (world: *World) {
    PLAYER_MOVEMENT_SPEED :: 10.;

    for player : each_entity(world, Player) {
        // normalize the dx vector so that moving diagonally isn't faster.
        if length(player.move_input) > 1 {
            player.move_input.value = unit_vector(player.move_input);
        }
        player.velocity.value = player.move_input.value * PLAYER_MOVEMENT_SPEED;
    }
}

reset_player_movements :: (world: *World) {
    for player : each_entity(world, Player) {
        player.move_input.value = .{};
    }
}


spawn_player :: (world: *World, player_id: u32) -> Entity_Handle(Player) {
    assert(g_is_server, "Only the server is allowed to spawn players");

    player := spawn_entity(*g_world, Player);
    player.name = cast(Name) sprint("Player (%)", player_id,, arena_allocator(world.arena));
    player.sprite = .{ "assets/player_character1.png", null, .{2.3, 2.3}, 0, 4, 0 };
    player.point_light = .{ intensity = 1., color = .{ 255. / 255., 197. / 255., 143. / 255. }, radius = 20. };
    set_base_value(*player.health, 10);

    player.replication.controlled_by = player_id;
    player.replication.flags |= .REPLICATE_TO_CLIENT;

    return player;
}
