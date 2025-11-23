Enemy :: struct {
    #insert #run as_base_entity(entities_per_bucket = 4);

    velocity: Velocity;
    health: Health; @NoSync
    body: Dynamic_Body;

    model: Voxel_Volume; @NoSync @NoSerialize
}


spawn_enemy :: (world: *World, spawn_location: Vector3) -> Entity_Handle(Enemy) {
    assert(g_is_server, "Only the server is allowed to spawn players");

    enemy := spawn_entity(*g_world, Enemy);
    set_base_value(*enemy.health, 10);

    move_entity_to(enemy, .{spawn_location.x, spawn_location.y, spawn_location.z});

    enemy.model.palette[8] = .{ color = .[80, 80, 80], emission = 0.};

    enemy.replication.flags |= .REPLICATE_TO_CLIENT;

    init_from_asset("assets/enemy.vox", *enemy.model,, global_allocator);
    move_entity_by(enemy, enemy.model.relative_transform);
    enemy.model.relative_transform = .{};

    //fill_sphere(*enemy.model, .{10, 10, 10}, 10, 8);

    enemy.body.type = .BOX;
    enemy.body.collider.box = get_local_bounds(enemy.model);

    return enemy;
}



timer := 0;
spawn_enemy_nearby :: (world: *World) {
    ENEMY_MAX :: 5;
    SPAWN_COOLDOWN :: 3000;
    SPAWN_RADIUS :: 50.;
    spawn_pos :Vector2;

    timer = timer - g_time.FIXED_TICK_RATE;
    if timer <= 0{
            if world.by_type._Enemy.count > ENEMY_MAX return;
            for each_entity(world, Player){
                spawn_pos = get_random_position_in_radius(it.position, SPAWN_RADIUS);
                enemy := spawn_enemy(world, .{spawn_pos.x, spawn_pos.y, 0});
            }

        timer = SPAWN_COOLDOWN;
    }
}

get_random_position_in_radius :: (center: Vector3, radius: float) -> Vector2 {
    angle := random_get_zero_to_one() * 2 * PI;
    
    distance := sqrt(random_get_zero_to_one()) * radius;
    
    result: Vector2;
    result.x = center.x + cos(angle) * distance;
    result.y = center.y + sin(angle) * distance;
    
    return result;
}