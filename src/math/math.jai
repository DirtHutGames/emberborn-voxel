Forward :: Vector3.{0., -1., 0.};
Right :: Vector3.{1., 0., 0.};
Up :: Vector3.{0., 0., 1.};

Iso_Forward :: #run sqrt(2.) * (Forward + Right);
Iso_Right :: #run sqrt(2.) * (Right - Forward);
Iso_Up :: Up;

get_angle :: inline (vec: Vector2) -> float {
    return atan2(vec.x, vec.y);
}

cross_product :: inline (a: Vector2, b: Vector2) -> float {
    return a.x * b.y - b.x * a.y;
}

find_intersection :: (ray: Ray, line_seg: Line_Segment, $epsilon := 0.000001) -> float, bool {
    v1 := ray.start - line_seg.start;
    v2 := line_seg.end - line_seg.start;
    v3 := Vector2.{-ray.dir.y, ray.dir.x};

    assert(abs(length(ray.dir) - 1.) < epsilon, "Ray has non-unit length %", length(ray.dir));

    dot := dot_product(v2, v3);
    if (abs(dot) < epsilon)
        return 0xffff_ffff, false;

    t1 := cross_product(v2, v1) / dot;
    t2 := dot_product(v1, v3) / dot;

    if (t1 >= 0.0 && (t2 >= 0.0 && t2 <= 1.0))
        return t1, true;

    return 0xffff_ffff, false;
}

find_intersection :: (a: Line_Segment, b: Line_Segment) -> Vector2 {
    // From http://paulbourke.net/geometry/lineline2d/
    s :=    ((b.end.x - b.start.x) * (a.start.y - b.start.y) - (b.end.y - b.start.y) * (a.start.x - b.start.x))
            / ((b.end.y - b.start.y) * (a.end.x - a.start.x) - (b.end.x - b.start.x) * (a.end.y - a.start.y));
    return .{a.start.x + s * (a.end.x - a.start.x), a.start.y + s * (a.end.y - a.start.y)};
}

radians :: inline (angle: float) -> float {
    return (PI / 180.) * angle;
}

degrees :: inline (angle: float) -> float {
    return (180. / PI) * angle;
}

equals :: inline (a: float, b: float, ERROR_MARGIN := 0.0001) -> bool {
    return abs(a - b) <= ERROR_MARGIN;
}

frac :: inline (v: Vector3) -> Vector3 {
    return .{frac(v.x), frac(v.y), frac(v.z)};
}

frac :: inline (v: Vector2) -> Vector2 {
    return .{frac(v.x), frac(v.y)};
}

step :: inline (a: float, b: float) -> float {
    return ifx b >= a then 1. else 0.;
}

step :: inline (a: Vector3, b: Vector3) -> Vector3 {
    return .{step(a.x, b.x), step(a.y, b.y), step(a.z, b.z)};
}

sign :: inline (f: float) -> float {
    return (0. < f).(float) - (f < 0).(float);
}

sign :: inline (a: Vector3) -> Vector3 {
    return .{sign(a.x), sign(a.y), sign(a.z)};
}

lerp :: (a: Vector3, b: Vector3, t: Vector3) -> Vector3 {
    return a + (b - a) * t;
}

lerp :: (a: Vector2, b: Vector2, t: Vector2) -> Vector2 {
    return a + (b - a) * t;
}

roundf :: inline (f: float) -> s64 {
    return ifx f >= 0.0 then cast(s64)(f + 0.5) else cast(s64)(f - 0.5);
}

operator / :: (q: Quaternion, f: float) -> Quaternion {
    return .{x = q.x / f, y = q.y / f, z = q.z / f, w = q.w / f};
}

inverse :: (q: Quaternion) -> Quaternion {
    return conjugate(q) / dot(q, q);
}

operator * :: (v: Vector3, q: Quaternion) -> Vector3 {
    return inverse(q) * v;
}

operator * :: (q: Quaternion, v: Vector3) -> Vector3 {
    q_vec := Vector3.{q.x, q.y, q.z};
    uv := cross(q_vec, v);
    uuv := cross(q_vec, uv);
    return v + ((uv * q.w) + uuv) * 2.;
}

TWO_PI :: 2. * PI;

#load "aabb_tree.jai";
#load "int_vector.jai";
#load "aabb.jai";
