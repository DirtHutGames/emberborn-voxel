Collider_Type :: enum {
    Voxel;
    Box;
}

// checks for overlaps but does not resolve any collisions
Sensor :: struct {
    type: Collider_Type;
}

Static_Body :: struct {
    type: Collider_Type;

    collider: Collider; @NoSync @NoSerialize
}

Dynamic_Body :: struct {
    type: Collider_Type;

    collider: Collider; @NoSync @NoSerialize
}

Collider :: union {
    box: AABB;
    voxel: *Voxel_Volume;
}
