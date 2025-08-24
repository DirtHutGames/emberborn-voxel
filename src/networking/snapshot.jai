create_snapshot :: (world: *World) -> Entity_Storage {
    result: Entity_Storage;

    for entity : world.all {
        //if test_flag_bit(entity.flags, .REPLICATE_TO_CLIENT) {
            snapshot_entity := alloc_entity_dynamic(*result, entity.type, entity.entity_id);
            copy_entity_dynamic(entity.type, snapshot_entity, entity.entity);
        //}
    }

    return result;
}
