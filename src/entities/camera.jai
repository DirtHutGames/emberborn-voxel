Camera :: struct {
    #insert #run as_base_entity();

    projection:         Matrix4;
    // optionally, cameras can be configured to follow any entity
    entity_to_track:    Weak_Entity_Handle;
}

compute_screen_projection :: () -> Matrix4 {
    scaled_window_half_width := (cast(float) g_window_width / 2.) / (PIXELS_PER_METER);
    scaled_window_half_height := (cast(float) g_window_height / 2.) / (PIXELS_PER_METER);
    return orthographic_projection_matrix(-scaled_window_half_width, scaled_window_half_width, -scaled_window_half_height, scaled_window_half_height, -1, 1);
}

update_camera_positions :: (world: *World) {
    SMOOTH_SPEED :: 15.;

    for cam : each_entity(world, Camera) {
        found, entity := resolve(*cam.entity_to_track);
        if found {
            target_location := cam.entity_to_track.entity.position;
            //assert(target_location != null);

            //camera_dist_to_target := distance(target_location, camera_positions[it]);

            //alpha := camera_dist_to_target;

            //// cubic easing function based on distance. further camera -> accelerate faster
            //speed_factor := 1. - pow(1 - alpha, 3.);

            //camera_positions[it].value = lerp(camera_positions[it], target_location, speed_factor * SMOOTH_SPEED * cast(float) g_delta_time);
            cam.position.value = target_location;
        }
    }
}

worldspace_to_viewspace :: (proj: Matrix4, view: Vector2, x: Vector2) -> Vector2 {
    clip := (proj * make_vector4(x - view, 0., 1.)).xy; // result in NDC centered at 0, 0
    clip.y *= -1;
    ndc := (clip + .{1., 1.}) / 2.;
    screen := ndc * Vector2.{xx g_window_width, xx g_window_height};
    return screen;
}

viewspace_to_worldspace :: (proj: Matrix4, view: Vector2, screen: Vector2) -> Vector2 {
    ndc := screen / Vector2.{xx g_window_width, xx g_window_height};
    clip := ndc * 2. - .{1., 1.};
    clip.y *= -1;
    success, inv_proj := inverse(proj);
    assert(success);
    world := inv_proj * make_vector4(clip, 0., 1.);
    world += make_vector4(view, 0, 0);
    return world.xy;
}
