Position :: #type,isa Vector3;

move_entity_by :: (entity: *Entity, delta: Vector3) {
    entity.position += delta;
}

move_entity_to :: (entity: *Entity, new_pos: Vector3) {
    entity.position = xx new_pos;
}
