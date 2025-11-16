Collider_Type :: enum {
    VOXEL;
    BOX;
}

// checks for overlaps but does not resolve any collisions
Sensor :: struct {
    type: Collider_Type;

    collider: Collider; @NoSync @NoSerialize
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


// Any_Physics_Body is used as an interface for all the above body types
Any_Physics_Body :: struct {
    type: Collider_Type;
    collider: Collider;
}