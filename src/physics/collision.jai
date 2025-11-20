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


debug_draw_collisions :: (world: *World) {
    if show_collisions {
        for each_entity_with(world, Static_Body) {
            world_box := translate(it._entity.position, get_coarse_bounds(it._Static_Body));
            draw_debug_box(world_box, color = .{1., 1., 0});
        }
        for each_entity_with(world, Dynamic_Body) {
            world_box := translate(it._entity.position, get_coarse_bounds(it._Dynamic_Body));
            draw_debug_box(world_box, color = .{0., 1., 1});
        }
    }
}

#scope_file

update_physics_scene :: (using world: *World) {
    if physics_scene.arena == null {
        physics_scene.arena = make_arena("Physics");
    }
    reset(physics_scene.arena);

    tree_reset(*physics_scene.tree,, arena_allocator(physics_scene.arena));

    for each_entity_with(world, Static_Body, Position) {
        body := it._Static_Body;

        proxy: Physics_Proxy = ---;
        proxy.entity = it._entity;
        proxy.collider = body.collider;

        if #complete body.type == {
            case .VOXEL;
                volume := get_fragment(it._entity, Voxel_Volume);
                if volume.arena == null then continue;
            case .BOX;
            case;
        }
        bounds := translate(get_coarse_bounds(body), it._Position);
        create_proxy(*physics_scene.tree, bounds, proxy);
    }
}

collect_broadphase_pairs :: (using world: *World) -> Xar(Broadphase_Pair) {
    ZoneScoped();

    overlaps: Xar(Broadphase_Pair);
    overlaps.allocator = arena_allocator(scratch_arena);

    for each_entity_with(world, Position, Dynamic_Body) {
        if it._Dynamic_Body.type != .BOX {
            log_error("Dynamic body collider type % is forbidden.", it._Dynamic_Body.type);
            continue;
        }

        // test overlaps against static bodies in the scene
        coarse_bounds := translate(get_coarse_bounds(it._Dynamic_Body), it._Position);
        for overlap : query(*physics_scene.tree, coarse_bounds) {
            if overlap.entity == it._entity then continue;

            xar_add(*overlaps, .{.{it._entity, it._Dynamic_Body.collider}, overlap, true});
        }
    }

    return overlaps;
}

solve :: (using physics_scene: *Physics_Scene, overlaps: Xar(Broadphase_Pair)) {
    ZoneScoped();

    xar_reset(*overlap_events);
    overlap_events.allocator = frame_allocator();

    for overlaps {
        is_overlap := false;
        if it.needs_solve {
            NUM_SOLVER_ITERS :: 2;
            for iter : 0..NUM_SOLVER_ITERS-1 {
                box_in_voxel_space := translate(it.a.collider.box, it.a.entity.position - (it.b.entity.position + it.b.collider.voxel.relative_transform));
                depth, penetration := voxel_vs_box_fast(it.b.collider.voxel, box_in_voxel_space, it.b.entity.position + it.b.collider.voxel.relative_transform);
                if depth > 0.0001 {
                    is_overlap = true;
                    move_entity_by(it.a.entity, penetration);
                }
            }
        }

        if is_overlap {
            xar_add(*overlap_events, .{it.a.entity, it.b.entity});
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
    needs_solve: bool;
}

get_coarse_bounds :: (body: $T/interface Any_Physics_Body) -> AABB {
    if #complete body.type == {
        case .VOXEL;
            return get_coarse_bounds(body.collider.voxel);
        case .BOX;
            return body.collider.box;
    }
}

#load "collision_tests.jai";