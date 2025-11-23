Physics_Scene :: struct {
    tree: BoundingTree(Physics_Proxy);

    overlap_events: Xar(Overlap_Event);
    arena: *Arena;
}

Overlap_Event :: struct {
    entity: *Entity;
    overlapped: *Entity;
}

physics_init :: () {
    num_cpus := get_number_of_processors();
    assert(num_cpus >= 1);
    if num_cpus > 128 then num_cpus = 128;
    // don't include hyperthreads in the count.
    num_cpus /= 2;
    // Only use N-1 threads to allow the main thread to process work.
    num_threads := max(num_cpus - 1, 1);

    init(*physics_thread_group, num_threads, solver_proc,, global_allocator /* #todo */);
    physics_thread_group.logging = false;

    start(*physics_thread_group);
}

physics_shutdown :: () {
    shutdown(*physics_thread_group,, global_allocator /* #todo */);
}

physics_step :: (world: *World) {
    xar_reset(*world.physics_scene.overlap_events);
    world.physics_scene.overlap_events.allocator = frame_allocator();

    update_physics_scene(world);
    overlaps := collect_broadphase_pairs(world);

    dispatch_solve(*world.physics_scene, overlaps);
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

dispatch_solve :: (using scene: *Physics_Scene, overlap: Xar(Broadphase_Pair)) {
    scoped_temp_alloc(scratch_arena);

    NUM_ITERS :: 2;
    for iter : 0..NUM_ITERS-1 {
        remaining := overlap.count;

        for overlap {
            work := New(Solver_Work_Unit,, arena_allocator(scratch_arena));

            work.pair = it;
            add_work(*physics_thread_group, work);
        }

        while remaining > 0 {
            results := get_completed_work(*physics_thread_group);
            for results {
                remaining -= 1;

                result := cast(*Solver_Work_Unit) it;

                if result.was_overlap {
                    // #todo: ensure this pair was only added once.
                    xar_add(*scene.overlap_events, .{result.pair.a.entity, result.pair.b.entity});

                    if result.pair.needs_solve {
                        move_entity_by(result.pair.a.entity, result.resolve_vector);
                    }
                }
            }
        }
    }
}

solver_proc :: (group: *Thread_Group, thread: *Thread, data: *void) -> Thread_Continue_Status {
    ZoneScoped();

    work := cast(*Solver_Work_Unit) data;

    a := work.pair.a;
    b := work.pair.b;

    box_in_voxel_space := translate(a.collider.box, a.entity.position - (b.entity.position + b.collider.voxel.relative_transform));
    depth, penetration := voxel_vs_box_fast(b.collider.voxel, box_in_voxel_space, b.entity.position + b.collider.voxel.relative_transform);
    if depth > 0.0001 {
        work.resolve_vector = penetration;
        work.was_overlap = true;
    }

    return .CONTINUE;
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

Solver_Work_Unit :: struct {
    // inputs
    pair: Broadphase_Pair;

    // outputs
    resolve_vector: Vector3;
    was_overlap: bool;
}

get_coarse_bounds :: (body: $T/interface Any_Physics_Body) -> AABB {
    if #complete body.type == {
        case .VOXEL;
            return get_coarse_bounds(body.collider.voxel);
        case .BOX;
            return body.collider.box;
    }
}

physics_thread_group: Thread_Group;

#load "collision_tests.jai";