Flip_Flags :: enum_flags u8 {
    NONE   :: 0;
    FLIP_X :: 1 << 0;
    FLIP_Y :: 1 << 1;
}

Sprite :: struct {
    sheet_path: string;

    sheet: *SpriteSheet; @NoSync @NoSerialize

    scale: Vector2 = .{1, 1};
    index: u32 = 0;
    z_order: u16 = 0;

    flip: Flip_Flags = 0;
}
