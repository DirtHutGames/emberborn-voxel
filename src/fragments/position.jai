Position :: struct {
    #as using value: Vector3;
}

lerp :: inline (a: Position, b: Position, alpha: float) -> Position {
    return .{inline lerp(a.value, b.value, alpha)};
}
