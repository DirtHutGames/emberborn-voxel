Position :: struct {
    #as using value: Vector2;
}

lerp :: inline (a: Position, b: Position, alpha: float) -> Position {
    return .{inline lerp(a.value, b.value, alpha)};
}
