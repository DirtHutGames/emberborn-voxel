g_volume: Entity_Handle(Voxel_Entity);

generate_test_level :: (world: *World) {
    g_volume = spawn_entity(*g_world, Voxel_Entity);
    g_volume.name = "Level";
    g_volume.body.type = .VOXEL;
    g_volume.body.collider.voxel = *g_volume.volume;

    load_vox_model("assets/VoxelGraveyard_DemoScene.vox", *g_volume.volume,, global_allocator);
    move_entity_to(*g_volume, g_volume.volume.relative_transform);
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