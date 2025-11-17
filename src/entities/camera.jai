Camera :: struct {
    #insert #run as_base_entity();

    // Camera rotation in euler angles: {yaw, pitch}
    projection: Matrix4;

    // projection * view (without translation)
    view_proj:  Matrix4;

    desired_position:       Vector3;
    desired_look_pos:       Vector3;

    fov:        float = 90.;

    // optionally, cameras can be configured to follow any entity
    entity_to_track: Weak_Entity_Handle;
    look_at_pos: Vector3;
    tracking_offset: Vector3;
}

recompute_camera_projection :: (using camera: *Camera) {
    aspect := g_window_width.(float) / g_window_height.(float);
    near_z := 0.01;

    WIDTH :: 1280*100;
    HEIGHT :: 720*100;

    f := 1.0 / tan(radians(fov) / 2.0);
    f_ar := f / aspect;

    projection = (Matrix4.{
        f_ar, 0.0,  0.0,  0.0,
        0.0,  -f,  0.0,  0.0,
        0.0, 0.0,  0.0,  near_z,
        0.0, 0.0, -1,  0.0});

    recompute_view_proj(camera);
}

recompute_view_proj :: (using camera: *Camera) {
    view := look_at(camera.position, camera.look_at_pos, Iso_Up);

    view_proj = projection * view;
}

update_camera_follows :: (world: *World) {
    alpha := 1. - pow(0.7, g_time.delta_time * 60.);
    for cam : each_entity(world, Camera) {
        found, entity := resolve(*cam.entity_to_track);
        if found {
            target_location := cam.entity_to_track.entity.position;

            cam.desired_look_pos = target_location;
            cam.desired_position = target_location + cam.tracking_offset;
        }

        // avoid lerping when close to target pos to avoid precision issues.
        if distance(cam.position, cam.desired_position) > 0.001 {
            move_entity_to(cam, lerp(cam.position, cam.desired_position, alpha));
        } else {
            move_entity_to(cam, cam.desired_position);
        }

        // avoid lerping when close to target pos to avoid precision issues.
        if distance(cam.position, cam.desired_look_pos) > 0.001 {
            cam.look_at_pos = lerp(cam.look_at_pos, cam.desired_look_pos, alpha);
        } else {
            cam.look_at_pos = cam.desired_look_pos;
        }

        recompute_view_proj(cam);
    }
}

// Returns the inverse of the projection matrix in screen coordinates (0..view_size) rather than (-1..1);
get_inverse_screen_proj :: (proj: Matrix4, view_size: Vector2i) -> Matrix4 {
    success, inv := inverse(proj);
    ensure(success);
    inv = translate(inv, .{-1., -1., 0.});
    inv = scale(inv, .{2. / view_size.x, 2. / view_size.y, 1.});
    return inv;
}

#scope_file

normalize_radians :: (f: float) -> float {
    r := roundf(f * (1. / TWO_PI));
    return f - (r * TWO_PI);
}

look_at :: (viewpoint: Vector3, look_at: Vector3, reference_up_vector: Vector3) -> Matrix4 {
    forward := look_at - viewpoint;
    normalize(*forward, fallback=Forward);

    left := cross_product(reference_up_vector, forward);
    normalize(*left, fallback=-1 * Right);

    up := cross_product(forward, left);
    normalize(*up, fallback=Up);  // Just for accuracy's sake.

    rotation := make_matrix_from_rows(left, up, forward * -1);
    return rotation;
}
