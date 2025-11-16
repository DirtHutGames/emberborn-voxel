Physics_Scene :: struct {
    tree: BoundingTree(Physics_Proxy);

    overlap_events: Xar(Overlap_Event);
    arena: *Arena;
}

Overlap_Event :: struct {
    entity: *Entity;
    overlapped: *Entity;
}

physics_step :: (world: *World) {
    update_physics_scene(world);
    overlaps := collect_broadphase_pairs(world);
    solve(*world.physics_scene, overlaps);
}

#scope_file

update_physics_scene :: (using world: *World) {
    if physics_scene.arena == null {
        physics_scene.arena = make_arena("Physics");
    }
    reset(physics_scene.arena);

    tree_reset(*physics_scene.tree,, arena_allocator(physics_scene.arena));

    for each_entity_with(world, Static_Body, Position, Voxel_Volume) {
        if it._Voxel_Volume.arena == null then continue;
        bounds := translate(get_local_bounds(it._Voxel_Volume), it._Position);
        proxy: Physics_Proxy;
        proxy.entity = it._entity;
        proxy.collider.voxel = it._Voxel_Volume;
        create_proxy(*physics_scene.tree, bounds, proxy);
    }
}

collect_broadphase_pairs :: (using world: *World) -> Xar(Broadphase_Pair) {
    ZoneScoped();

    overlaps: Xar(Broadphase_Pair);
    overlaps.allocator = arena_allocator(scratch_arena);

    for each_entity_with(world, Position, Dynamic_Body) {
        if it._Dynamic_Body.type != .Box {
            log_error("Dynamic body collider type % is forbidden.", it._Dynamic_Body.type);
            continue;
        }

        coarse_bounds := translate(get_coarse_bounds(it._Dynamic_Body), it._Position);
        for overlap : query(*physics_scene.tree, coarse_bounds) {
            if overlap.entity == it._entity then continue;

            xar_add(*overlaps, .{.{it._entity, it._Dynamic_Body.collider}, overlap});
        }
    }

    return overlaps;
}

solve :: (using physics_scene: *Physics_Scene, overlaps: Xar(Broadphase_Pair)) {
    ZoneScoped();

    xar_reset(*overlap_events);
    overlap_events.allocator = frame_allocator();

    for overlaps {
        NUM_SOLVER_ITERS :: 4;
        for iter : 0..NUM_SOLVER_ITERS-1 {
            box_in_voxel_space := translate(it.a.collider.box, it.a.entity.position - it.b.entity.position);
            depth, penetration := voxel_vs_box(it.b.collider.voxel, box_in_voxel_space);
            if depth > 0.0001 {
                if iter == 0 then xar_add(*overlap_events, .{it.a.entity, it.b.entity});
                it.a.entity.position.value += penetration;
            }
        }
    }
}

Physics_Proxy :: struct {
    entity: *Entity;
    collider: Collider;
}

Broadphase_Pair :: struct {
    a: Physics_Proxy;
    b: Physics_Proxy;
}

get_coarse_bounds :: (body: Dynamic_Body) -> AABB {
    if #complete body.type == {
        case .Voxel;
            return get_local_bounds(body.collider.voxel);
        case .Box;
            return body.collider.box;
    }
}

#load "collision_tests.jai";