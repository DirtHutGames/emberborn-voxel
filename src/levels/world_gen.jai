g_volume: Entity_Handle(Voxel_Entity);

generate_test_level :: (world: *World) {
    g_volume = spawn_entity(*g_world, Voxel_Entity);
    g_volume.name = "Level";
    g_volume.body.type = .VOXEL;
    g_volume.body.collider.voxel = *g_volume.volume;

    for f: 0..24 {
        for l: 0..24 {
            for u: 0..5 {
                fill_sector(*g_volume.volume, .{forward = xx f, left = xx l, up = xx u}, 253);
            }
        }
    }

    for f: 0..24 {
        for l: 0..24 {
            fill_sector(*g_volume.volume, .{forward = xx f, left = xx l, up = 5}, 232);
        }
    }
    
    // move the volume so that the center is at 0,0 in x/y and top of the volume is at z=0
    bounds := get_local_bounds(g_volume.volume);
    center := box_center(bounds);
    move_entity_to(g_volume, -1 * .{center.x, center.y, bounds.max.z});

    init_from_asset("assets/world.vox", *g_volume.volume,, global_allocator);

    g_volume.volume.relative_transform = .{};
    

    light1 := spawn_entity(world, Point_Light);
    light1.position = .{.{20., 20., 200.}};
    light1.intensity = 200;
    light1.color = .{171., 255., 216.};
    light1.radius = 500;

    light2 := spawn_entity(world, Point_Light);
    light2.position = .{.{200., 200., 200.}};
    light2.intensity = 100;
    light2.color = .{171., 255., 216.};
    light2.radius = 500;
}