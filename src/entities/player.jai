Player :: struct {
    #insert #run as_base_entity(entities_per_bucket = 4);

    velocity: Velocity;
    move_input: Move_Input;
    health: Health; @NoSync
    body: Dynamic_Body;

    model: Voxel_Volume; @NoSync @NoSerialize
}

g_local_player: Entity_Handle(Player);

MovePlayerUp :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.forward += 1;
    }
} @RegisterInputAction

MovePlayerDown :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.forward -= 1;
    }
} @RegisterInputAction

MovePlayerLeft :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.right -= 1;
    }
} @RegisterInputAction

MovePlayerRight :: (world: *World, key_state: Key_Current_State) {
    success, local_player := resolve(*g_local_player);
    if success {
        local_player.move_input.right += 1;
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
    PLAYER_MOVEMENT_SPEED :: 100.;

    for player : each_entity(world, Player) {
        velocity := player.move_input.right * Iso_Right + player.move_input.forward * Iso_Forward;
        velocity = normalize(velocity);
        player.velocity.value = velocity * PLAYER_MOVEMENT_SPEED;
    }
}

reset_player_movements :: (world: *World) {
    for player : each_entity(world, Player) {
        player.move_input = .{};
    }
}


spawn_player :: (world: *World, player_id: u32) -> Entity_Handle(Player) {
    assert(g_is_server, "Only the server is allowed to spawn players");

    player := spawn_entity(*g_world, Player);
    player.name = cast(Name) sprint("Player (%)", player_id,, arena_allocator(world.arena));
    set_base_value(*player.health, 10);

    move_entity_to(player, Iso_Up * 10 + Iso_Forward * 0 + Iso_Right * 10);

    player.replication.controlled_by = player_id;
    player.replication.flags |= .REPLICATE_TO_CLIENT;

    player.model.palette[8] = .{ color = .[80, 80, 80], emission = 0.};
    player.model.relative_transform = Vector3.{1, 1, 1} * -10;

    //fill_sphere(*player.model, .{10, 10, 10}, 10, 8);
    fill_space(*player.model, .{0, 0, 0}, .{20, 20, 20}, 8);

    player.body.type = .BOX;
    player.body.collider.box = make_aabb(.{0, 0, 0}, .{20, 20, 20});

    return player;
}

cleanup :: (player: *Player) {
    destroy_resources(*player.model);
}
