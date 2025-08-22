Position :: struct {
    #as using value: Vector2;
}

Name :: #type,isa string;

Camera :: struct {
    #insert #run as_base_entity();

    projection:         Matrix4;
    // optionally, cameras can be configured to follow any entity
    entity_to_track:    Dynamic_Entity_Handle;
}

Flip_Flags :: enum_flags u8 {
    NONE   :: 0;
    FLIP_X :: 1 << 0;
    FLIP_Y :: 1 << 1;
}

Sprite :: struct {
    sheet_path: string;

    sheet: *SpriteSheet;

    scale: Vector2 = .{1, 1};
    index: u32 = 0;
    z_order: u16 = 0;

    flip: Flip_Flags = 0;
}

Point_Light :: struct {
    #insert #run as_base_entity();

    color: Vector3;
    radius: float;
    intensity: float;
}

Player :: struct {
    #insert #run as_base_entity();
    sprite: Sprite;
    point_light: Point_Light;
}

