Camera :: struct {
    #insert #run as_base_entity();

    projection:         Matrix4;
    // optionally, cameras can be configured to follow any entity
    entity_to_track:    Dynamic_Entity_Handle;
}
