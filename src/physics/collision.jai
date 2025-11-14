Physics_Scene :: struct {
    tree: BoundingTree(*Entity);

    arena: *Arena;
}

physics_step :: (world: *World) {
    update_physics_scene(world);
    collect_overlap_pairs(world);
}

#scope_file

update_physics_scene :: (using world: *World) {
    if physics_scene.arena == null {
        physics_scene.arena = make_arena("Physics");
    }
    reset(physics_scene.arena);

    tree_reset(*physics_scene.tree,, arena_allocator(physics_scene.arena));

    for each_entity_with(world, Static_Body, Position, Voxel_Volume) {
        bounds := translate(get_local_bounds(it._Voxel_Volume), it._Position);
        create_proxy(*physics_scene.tree, bounds, it._entity);
    }

    for each_entity_with(world, Dynamic_Body, Position, Voxel_Volume) {
        bounds := translate(get_local_bounds(it._Voxel_Volume), it._Position);
        create_proxy(*physics_scene.tree, bounds, it._entity);
    }
}

collect_overlap_pairs :: (using world: *World) {
    push_scoped_temp_alloc(scratch_arena);
    overlaps: [..] Overlap_Pair;

    for each_entity_with(world, Position, Dynamic_Body, Voxel_Volume) {
        bounds := translate(get_local_bounds(it._Voxel_Volume), it._Position);
        for overlap : query(*physics_scene.tree, bounds) {
            if overlap == it._entity then continue;

            // #TODO: determine if the volumes overlap in second step:
            array_add(*overlaps, .{it._entity, overlap});
        }
    }
    for overlaps {
        log("Entity overlap detected: % - %", it.a.name, it.b.name);
    }
}

Overlap_Pair :: struct {
    a: *Entity;
    b: *Entity;
}