// Axis aligned bounding box
AABB :: struct  {
    min: Vector3;
    max: Vector3;
    valid: bool;
}

operator== :: (a: AABB, b: AABB) -> bool {
    return a.min == b.min && a.max == b.max;
}

Line_Segment :: struct {
    start: Vector2;
    end: Vector2;
}

Ray :: struct {
    start: Vector2;
    dir: Vector2;
}

make_aabb :: inline (center: Vector3, extent: Vector3) -> AABB {
    half_extent := extent / 2.;
    return .{min = center - half_extent, max = center + half_extent, valid = true};
}

// returns true if the bounding box contains the vector
is_inside :: inline (using box: AABB, vec: Vector3) -> bool #symmetric {
    ensure(box.valid);
    return  (vec.x >= min.x && vec.x <= max.x) &&
            (vec.y >= min.y && vec.y <= max.y) &&
            (vec.z >= min.z && vec.z <= max.z);
}

intersects :: (a: AABB, b: AABB) -> bool {
    ensure(a.valid && b.valid);
    if a.max.x < b.min.x || a.min.x > b.max.x then return false;
    if a.max.y < b.min.y || a.min.y > b.max.y then return false;
    if a.max.z < b.min.z || a.min.z > b.max.z then return false;
    return true;
} @NoProfile

intersect :: (a: AABB, b: AABB) -> AABB {
    ensure(a.valid && b.valid);
    r: AABB;
    r.valid = true;

    r.min.x = max(a.min.x, b.min.x);
    r.min.y = max(a.min.y, b.min.y);
    r.min.z = max(a.min.z, b.min.z);

    r.max.x = min(a.max.x, b.max.x);
    r.max.y = min(a.max.y, b.max.y);
    r.max.z = min(a.max.z, b.max.z);

    return r;
} @NoProfile

operator+ :: inline (a: AABB, b: AABB) -> AABB {
    if !a.valid then return b;
    if !b.valid then return a;
    return .{min(a.min, b.min), max(a.max, b.max), true};
} @NoProfile

area :: inline (aabb: AABB) -> float {
    ensure(aabb.valid);
    return (aabb.max.x - aabb.min.x) * (aabb.max.y - aabb.min.y);
} @NoProfile

surface_area :: inline (aabb: AABB) -> float {
    ensure(aabb.valid);
    return (aabb.max.x - aabb.min.x) * (aabb.max.y - aabb.min.y);
} @NoProfile

merge :: inline (a: AABB, b: AABB) -> AABB {
    return a + b;
}

expand :: inline (aabb: AABB, r: Vector3) -> AABB {
    return .{aabb.min - r, aabb.max + r, true};
}

translate:: inline (using box: AABB, translation: Vector3) -> AABB #symmetric {
    return .{min = min + translation, max = max + translation, valid = true};
}

box_center :: inline (using box: AABB) -> Vector3 {
    return .{ (min.x + max.x) / 2., (min.y + max.y) / 2., (min.z + max.z) / 2. };
}

box_extent :: inline (using box: AABB) -> Vector3 {
    return max - min;
}


minkowsky_difference :: (a: AABB, b: AABB) -> AABB {
    top_left := a.min - b.max;
    extent := box_extent(a) + box_extent(b);
    return make_aabb(top_left + (extent / 2.), extent);
} @NoProfile

closest_point_on_aabb :: (using box: AABB, point: Vector3) -> Vector3, float {
    min_dist := abs(point.x - min.x);
    point_on_bounds := Vector3.{min.x, point.y, point.z};

    d := abs(max.x - point.x);
    if d < min_dist {
        min_dist = d;
        point_on_bounds = Vector3.{max.x, point.y, point.z};
    }

    d = abs(max.y - point.y);
    if d < min_dist {
        min_dist = d;
        point_on_bounds = Vector3.{point.x, max.y, point.z};
    }

    d = abs(min.y - point.y);
    if d < min_dist {
        min_dist = d;
        point_on_bounds = Vector3.{point.x, min.y, point.z};
    }

    d = abs(max.z - point.z);
    if d < min_dist {
        min_dist = d;
        point_on_bounds = Vector3.{point.x, point.y, max.z};
    }

    d = abs(min.z - point.z);
    if d < min_dist {
        min_dist = d;
        point_on_bounds = Vector3.{point.x, point.y, min.z};
    }

    return point_on_bounds, min_dist;
} @NoProfile
