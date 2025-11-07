Rotation :: struct {
    #as using value: Quaternion;
}

lerp :: inline (a: Rotation, b: Rotation, alpha: float) -> Rotation {
    return .{inline lerp(a.value, b.value, alpha)};
}
