Position :: struct {
    #as using _v: Vector3;
}

move_entity_by :: (entity: *Entity, delta: Vector3) {
    entity.position._v += delta;
}

move_entity_to :: (entity: *Entity, delta: Vector3) {
    entity.position._v = delta;
}

lerp :: inline (a: Position, b: Position, alpha: float) -> Position {
    return .{inline lerp(a._v, b._v, alpha)};
}
