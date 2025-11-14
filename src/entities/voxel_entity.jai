Voxel_Entity :: struct {
    #insert #run as_base_entity();

    volume: Voxel_Volume;
    body: Static_Body;
}

cleanup :: (voxel_entity: *Voxel_Entity) {
    destroy_resources(*voxel_entity.volume);
}
