#scope_export

TextureHandle :: enum u32 {}

SpriteSheet :: struct {
    texture: TextureHandle;

    /** Size of a single sprite in the sheet: (only supports square sprites for now) */
    extent: u32;

    /** distance between entries in the sprite sheet, if it is not packed. */
    x_offset: u32;
    y_offset: u32;

    /** amount of sprite contained in the sprite sheet. */
    width_in_sprites: u32;
    heigth_in_sprites: u32;
}

g_blue_noise: TextureHandle;
g_skybox: TextureHandle;

load_all_assets :: () {

    //g_blue_noise = load_texture("assets/textures/blue_noise.png", .R8G8_UINT);

    stbi_set_flip_vertically_on_load(1);

    preload_vox_model("assets/world.vox");
    preload_vox_model("assets/player.vox");
    preload_vox_model("assets/enemy.vox");

    log("Asset loading complete");
}

init_from_asset :: (filename: string, using volume: *Voxel_Volume) {
    asset_volume := get_voxel_asset(filename);
    copy_volume(volume, asset_volume);
}

get_voxel_asset :: (filename: string) -> *Voxel_Volume {
    model := table_find_pointer(*vox_models, filename);
    if model then return *model.volume;
    return null;
}

get_spritesheet :: (filename: string) -> *SpriteSheet {
    result := table_find_pointer(*sprite_sheets, filename);
    return result;
}

/*
load_spritesheet :: (filename: string, extent: u32, x_offset: u32, y_offset: u32, width_in_sprites: u32, heigth_in_sprites: u32) -> *SpriteSheet {
    // check if we already have this spritesheet in the asset cache:
    result := table_find_pointer(*sprite_sheets, filename);
    if result != null then return result;

    key := copy_string(filename,, global_allocator);
    texture := load_texture(filename);

    result = table_add(*sprite_sheets, key, .{texture, extent, x_offset, y_offset,width_in_sprites, heigth_in_sprites},, global_allocator);
    assert(result != null);

    return result;
}

get_texture :: (filename: string) -> TextureHandle {
    result := table_find_pointer(*textures, filename);
    if result == null then return load_texture(filename);

    return << result;
}

load_texture :: (filename: string, format: Format = .R8G8B8A8_SRGB) -> TextureHandle {
    key := copy_string(filename,, global_allocator);
    result := table_add(*textures, key, 0,, global_allocator);
    texture := texture_load(filename, format);
    << result = texture;

    log("Loaded new texture asset: %", filename);
    return << result;
}

load_cubemap :: (filename: string) -> TextureHandle {
    key := copy_string(filename,, global_allocator);
    result := table_add(*textures, key, 0,, global_allocator);
    texture := cubemap_texture_load(filename);
    << result = texture;

    log("Loaded new cubemap asset: %", filename);
    return << result;
}
*/

#scope_file

preload_vox_model :: (filename: string) {
    model := table_add(*vox_models, filename, .{},, global_allocator);

    // #todo: async
    load_vox_file(filename, *model.volume,, global_allocator);
}

Voxel_Model :: struct {
    volume: Voxel_Volume;

    // wait on this condition variable to ensure the model is async loaded
    // #todo
    //ready: Condition_Variable;
}

sprite_sheets: Table(string, SpriteSheet);
textures: Table(string, TextureHandle);
vox_models: Table(string, Voxel_Model);

#import "Hash_Table";
#import "stb_image";

