Voxel_Entity :: struct {
    #insert #run as_base_entity();

    volume: Simulated_Volume;
    body: Static_Body;
}

Simulated_Voxel_Entity :: struct {
    #insert #run as_base_entity();

    volume: Simulated_Volume;
    body: Static_Body;
}

cleanup :: (voxel_entity: *Voxel_Entity) {
    destroy_resources(*voxel_entity.volume);
}

cleanup :: (voxel_entity: *Simulated_Voxel_Entity) {
    destroy_resources(*voxel_entity.volume);
}
