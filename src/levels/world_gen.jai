generate_test_level :: (world: *World) {
    g_volume := spawn_entity(*g_world, Voxel_Entity);
    g_volume.name = "Level";

    fill_space(*g_volume.volume, .{forward = 0,   left = 0,   up = 0},   .{forward = 1000, left = 1000, up = 5}, 1);
    fill_space(*g_volume.volume, .{forward = 0,   left = 0,   up = 0},   .{forward = 250, up = 20, left = 5}, 1);
    fill_space(*g_volume.volume, .{forward = 0,   left = 0,   up = 0},   .{forward = 5,   up = 20, left = 250}, 1);
    fill_space(*g_volume.volume, .{forward = 245, left = 0,   up = 0},   .{forward = 250, up = 20, left = 250}, 1);
    fill_space(*g_volume.volume, .{forward = 0,   left = 245, up = 0}, .{forward = 250, up = 20, left = 250}, 1);

    fill_space(*g_volume.volume, .{forward = 110, left = 110, up = 0}, .{forward = 130, up = 20, left = 130}, material = 6);

    fill_space(*g_volume.volume, .{forward = 90, left = 100, up = 0}, .{forward = 95, up = 20, left = 150}, 1);

    fill_space(*g_volume.volume, .{forward = 50, left = 110, up = 0}, .{forward = 70, up = 20, left = 130}, material = 7);


    g_volume.volume.palette[1] = .{ color = .[60, 130, 56], emission = 0.};
    g_volume.volume.palette[2] = .{ color = .[70, 150, 64], emission = 0.};
    g_volume.volume.palette[3] = .{ color = .[138, 160, 72], emission = 0.};
    g_volume.volume.palette[4] = .{ color = .[110, 150, 64], emission = 0.};
    g_volume.volume.palette[5] = .{ color = .[120, 120, 120], emission = 0.};
    g_volume.volume.palette[6] = .{ color = .[255, 100, 100], emission = 20.};
    g_volume.volume.palette[7] = .{ color = .[100, 100, 255], emission = 20.};
    g_volume.volume.palette[8] = .{ color = .[80, 80, 80], emission = 0.};
}