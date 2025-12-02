Vector3i :: struct {
    x, y, z: s32;
#place x;
    forward: s32 = ---;
#place y;
    left: s32 = ---;
#place z;
    up: s32 = ---;
}

Vector3u :: struct {
    x, y, z: u32;
#place x;
    forward: u32 = ---;
#place y;
    left: u32 = ---;
#place z;
    up: u32 = ---;
}

make_vector3i :: (v: Vector3) -> Vector3i {
    return .{xx v.x, xx v.y, xx v.z};
}

make_vector3i :: (v: s32) -> Vector3i {
    return .{v, v, v};
}

make_vector3 :: (v: Vector3i) -> Vector3 {
    return .{xx v.x, xx v.y, xx v.z};
}

make_vector3 :: (v: Vector3u) -> Vector3 {
    return .{xx v.x, xx v.y, xx v.z};
}

max :: inline (v1: Vector3i, v2: Vector3i) -> Vector3i {
    return .{Max(v1.x, v2.x), Max(v1.y, v2.y), Max(v1.z, v2.z)};
}

operator / :: (a: Vector3i, b: s32) -> Vector3i {
    return .{a.x / b, a.y / b, a.z / b};
}

operator * :: (a: Vector3i, b: Vector3i ) -> Vector3i {
    return .{a.x * b.x, a.y * b.y, a.z * b.z};
}

operator * :: (a: Vector3i, b: s32 ) -> Vector3i {
    return .{a.x * b, a.y * b, a.z * b};
}

operator + :: (a: Vector3i, b: Vector3i) -> Vector3i {
    return .{a.x + b.x, a.y + b.y, a.z + b.z};
}

operator - :: (a: Vector3i, b: Vector3i) -> Vector3i {
    return .{a.x - b.x, a.y - b.y, a.z - b.z};
}

operator + :: (a: Vector3i, b: s32) -> Vector3i #symmetric {
    return .{a.x + b, a.y + b, a.z + b};
}

operator - :: (a: Vector3i, b: s32) -> Vector3i #symmetric {
    return .{a.x - b, a.y - b, a.z - b};
}

operator - :: (a: Vector3i) -> Vector3i {
    return .{-a.x, -a.y, -a.z};
}

operator >> :: (a: Vector3i, b: Vector3i) -> Vector3i {
    return .{a.x >> b.x, a.y >> b.y, a.z >> b.z};
}

operator >> :: (a: Vector3i, b: s32) -> Vector3i {
    return .{a.x >> b, a.y >> b, a.z >> b};
}

operator & :: (a: Vector3i, b: s32) -> Vector3i {
    return .{a.x & b, a.y & b, a.z & b};
}

Vector2i :: struct {
    x, y: s32;
}

Vector2u :: struct {
    x, y: u32;
}

operator / :: (a: Vector2i, b: Vector2i) -> Vector2i {
    return .{a.x / b.x, a.y / b.y};
}

operator / :: (a: Vector2u, b: Vector2u) -> Vector2u {
    return .{a.x / b.x, a.y / b.y};
}

min :: inline (v1: Vector3i, v2: Vector3i) -> Vector3i {
    return .{Min(v1.x, v2.x), Min(v1.y, v2.y), Min(v1.z, v2.z)};
}
