//
// This file was auto-generated using the following command:
//
// jai ./generate.jai - -compile
//





// denotes an invalid group index. Usually this is only applicable to the scene's root group's parent.
k_invalid_group_index: u32 : U32_MAX;

// denotes an invalid layer index. Can happen for instances and groups at least.
k_invalid_layer_index: u32 : U32_MAX;

// color
ogt_vox_rgba :: struct {
    r: u8; // red, green, blue and alpha components of a color.
    g: u8; // red, green, blue and alpha components of a color.
    b: u8; // red, green, blue and alpha components of a color.
    a: u8; // red, green, blue and alpha components of a color.
}

// column-major 4x4 matrix
ogt_vox_transform :: struct {
    m00: float; // column 0 of 4x4 matrix, 1st three elements = x axis vector, last element always 0.0
    m01: float; // column 0 of 4x4 matrix, 1st three elements = x axis vector, last element always 0.0
    m02: float; // column 0 of 4x4 matrix, 1st three elements = x axis vector, last element always 0.0
    m03: float; // column 0 of 4x4 matrix, 1st three elements = x axis vector, last element always 0.0
    m10: float; // column 1 of 4x4 matrix, 1st three elements = y axis vector, last element always 0.0
    m11: float; // column 1 of 4x4 matrix, 1st three elements = y axis vector, last element always 0.0
    m12: float; // column 1 of 4x4 matrix, 1st three elements = y axis vector, last element always 0.0
    m13: float; // column 1 of 4x4 matrix, 1st three elements = y axis vector, last element always 0.0
    m20: float; // column 2 of 4x4 matrix, 1st three elements = z axis vector, last element always 0.0
    m21: float; // column 2 of 4x4 matrix, 1st three elements = z axis vector, last element always 0.0
    m22: float; // column 2 of 4x4 matrix, 1st three elements = z axis vector, last element always 0.0
    m23: float; // column 2 of 4x4 matrix, 1st three elements = z axis vector, last element always 0.0
    m30: float; // column 3 of 4x4 matrix. 1st three elements = translation vector, last element always 1.0
    m31: float; // column 3 of 4x4 matrix. 1st three elements = translation vector, last element always 1.0
    m32: float; // column 3 of 4x4 matrix. 1st three elements = translation vector, last element always 1.0
    m33: float; // column 3 of 4x4 matrix. 1st three elements = translation vector, last element always 1.0
}

ogt_vox_transform_get_identity :: () -> ogt_vox_transform #foreign ogt_vox "?ogt_vox_transform_get_identity@@YA?AUogt_vox_transform@@XZ";
ogt_vox_transform_multiply :: (a: *ogt_vox_transform, b: *ogt_vox_transform) -> ogt_vox_transform #foreign ogt_vox "?ogt_vox_transform_multiply@@YA?AUogt_vox_transform@@AEBU1@0@Z";
ogt_vox_transform_multiply :: (a: ogt_vox_transform, b: ogt_vox_transform) -> ogt_vox_transform #no_context {
    return ogt_vox_transform_multiply(*a, *b);
}

// a palette of colors
ogt_vox_palette :: struct {
    color: [256] ogt_vox_rgba; // palette of colors. use the voxel indices to lookup color from the palette.
}

// Extended Material Chunk MATL types
ogt_matl_type :: enum s32 {
    diffuse :: 0;
    metal   :: 1;
    glass   :: 2;
    emit    :: 3;
    blend   :: 4;
    media   :: 5;

    ogt_matl_type_diffuse :: diffuse;
    ogt_matl_type_metal   :: metal;
    ogt_matl_type_glass   :: glass;
    ogt_matl_type_emit    :: emit;
    ogt_matl_type_blend   :: blend;
    ogt_matl_type_media   :: media;
}

ogt_cam_mode :: enum s32 {
    perspective  :: 0;
    free         :: 1;
    pano         :: 2;
    orthographic :: 3;
    isometric    :: 4;
    unknown      :: 5;

    ogt_cam_mode_perspective  :: perspective;
    ogt_cam_mode_free         :: free;
    ogt_cam_mode_pano         :: pano;
    ogt_cam_mode_orthographic :: orthographic;
    ogt_cam_mode_isometric    :: isometric;
    ogt_cam_mode_unknown      :: unknown;
}

// Content Flags for ogt_vox_matl values for a given material
k_ogt_vox_matl_have_metal: u32 : 1 << 0;
k_ogt_vox_matl_have_rough: u32 : 1 << 1;
k_ogt_vox_matl_have_spec: u32 : 1 << 2;
k_ogt_vox_matl_have_ior: u32 : 1 << 3;
k_ogt_vox_matl_have_att: u32 : 1 << 4;
k_ogt_vox_matl_have_flux: u32 : 1 << 5;
k_ogt_vox_matl_have_emit: u32 : 1 << 6;
k_ogt_vox_matl_have_ldr: u32 : 1 << 7;
k_ogt_vox_matl_have_trans: u32 : 1 << 8;
k_ogt_vox_matl_have_alpha: u32 : 1 << 9;
k_ogt_vox_matl_have_d: u32 : 1 << 10;
k_ogt_vox_matl_have_sp: u32 : 1 << 11;
k_ogt_vox_matl_have_g: u32 : 1 << 12;
k_ogt_vox_matl_have_media: u32 : 1 << 13;

// media type for blend, glass and cloud materials
ogt_media_type :: enum s32 {
    absorb  :: 0;
    scatter :: 1;
    emit    :: 2;
    sss     :: 3;

    ogt_media_type_absorb  :: absorb;
    ogt_media_type_scatter :: scatter;
    ogt_media_type_emit    :: emit;
    ogt_media_type_sss     :: sss;
}

// Extended Material Chunk MATL information
ogt_vox_matl :: struct {
    content_flags: u32; // set of k_ogt_vox_matl_* OR together to denote contents available
    media_type:    ogt_media_type; // media type for blend, glass and cloud materials
    type:          ogt_matl_type;
    metal:         float;
    rough:         float; // roughness
    spec:          float; // specular
    ior:           float; // index of refraction
    att:           float; // attenuation
    flux:          float; // radiant flux (power)
    emit:          float; // emissive
    ldr:           float; // low dynamic range
    trans:         float; // transparency
    alpha:         float;
    d:             float; // density
    sp:            float;
    g:             float;
    media:         float;
}

// Extended Material Chunk MATL array of materials
ogt_vox_matl_array :: struct {
    matl: [256] ogt_vox_matl; // extended material information from Material Chunk MATL
}

ogt_vox_cam :: struct {
    camera_id: u32;
    mode:      ogt_cam_mode;
    focus:     [3] float; // the target position
    angle:     [3] float; // rotation in degree - pitch (-180 to +180), yaw (0 to 360), roll (0 to 360)
    radius:    float; // distance of camera position from target position, also controls frustum in MV for orthographic/isometric modes
    frustum:   float; // 'height' of near plane of frustum, either orthographic height in voxels or tan( fov/2.0f )
    fov:       s32; // angle in degrees for height of field of view, ensure to set frustum as only used when changed in MV UI
}

ogt_vox_sun :: struct {
    intensity: float;
    area:      float; // 1.0 ~= 43.5 degrees
    angle:     [2] float; // elevation, azimuth
    rgba:      ogt_vox_rgba;
    disk:      bool; // visible sun disk
}

// a 3-dimensional model of voxels
ogt_vox_model :: struct {
    size_x:     u32; // number of voxels in the local x dimension
    size_y:     u32; // number of voxels in the local y dimension
    size_z:     u32; // number of voxels in the local z dimension
    voxel_hash: u32; // hash of the content of the grid.
    voxel_data: *u8; // grid of voxel data comprising color indices in x -> y -> z order. a color index of 0 means empty, all other indices mean solid and can be used to index the scene's palette to obtain the color for the voxel.
}

// a keyframe for animation of a transform
ogt_vox_keyframe_transform :: struct {
    frame_index: u32;
    transform:   ogt_vox_transform;
}

// a keyframe for animation of a model
ogt_vox_keyframe_model :: struct {
    frame_index: u32;
    model_index: u32;
}

// an animated transform
ogt_vox_anim_transform :: struct {
    keyframes:     *ogt_vox_keyframe_transform;
    num_keyframes: u32;
    loop:          bool;
}

// an animated model
ogt_vox_anim_model :: struct {
    keyframes:     *ogt_vox_keyframe_model;
    num_keyframes: u32;
    loop:          bool;
}

// an instance of a model within the scene
ogt_vox_instance :: struct {
    name:           *u8; // name of the instance if there is one, will be NULL otherwise.
    transform:      ogt_vox_transform; // orientation and position of this instance on first frame of the scene. This is relative to its group local transform if group_index is not 0
    model_index:    u32; // index of the model used by this instance on the first frame of the scene. used to lookup the model in the scene's models[] array.
    layer_index:    u32; // index of the layer used by this instance. used to lookup the layer in the scene's layers[] array.
    group_index:    u32; // this will be the index of the group in the scene's groups[] array. If group is zero it will be the scene root group and the instance transform will be a world-space transform, otherwise the transform is relative to the group.
    hidden:         bool; // whether this instance is individually hidden or not. Note: the instance can also be hidden when its layer is hidden, or if it belongs to a group that is hidden.
    transform_anim: ogt_vox_anim_transform; // animation for the transform
    model_anim:     ogt_vox_anim_model; // animation for the model_index
}

// describes a layer within the scene
ogt_vox_layer :: struct {
    name:   *u8; // name of this layer if there is one, will be NULL otherwise.
    color:  ogt_vox_rgba; // color of the layer.
    hidden: bool; // whether this layer is hidden or not.
}

// describes a group within the scene
ogt_vox_group :: struct {
    name:               *u8; // name of the group if there is one, will be NULL otherwise
    transform:          ogt_vox_transform; // transform of this group relative to its parent group (if any), otherwise this will be relative to world-space.
    parent_group_index: u32; // if this group is parented to another group, this will be the index of its parent in the scene's groups[] array, otherwise this group will be the scene root group and this value will be k_invalid_group_index
    layer_index:        u32; // which layer this group belongs to. used to lookup the layer in the scene's layers[] array.
    hidden:             bool; // whether this group is hidden or not.
    transform_anim:     ogt_vox_anim_transform; // animated transform data
}

// the scene parsed from a .vox file.
ogt_vox_scene :: struct {
    file_version:     u32; // version of the .vox file format.
    num_models:       u32; // number of models within the scene.
    num_instances:    u32; // number of instances in the scene (on anim frame 0)
    num_layers:       u32; // number of layers in the scene
    num_groups:       u32; // number of groups in the scene
    num_color_names:  u32; // number of color names in the scene
    color_names:      **u8; // array of color names. size is num_color_names
    models:           **ogt_vox_model; // array of models. size is num_models
    instances:        *ogt_vox_instance; // array of instances. size is num_instances
    layers:           *ogt_vox_layer; // array of layers. size is num_layers
    groups:           *ogt_vox_group; // array of groups. size is num_groups
    palette:          ogt_vox_palette; // the palette for this scene
    materials:        ogt_vox_matl_array; // the extended materials for this scene
    num_cameras:      u32; // number of cameras for this scene
    cameras:          *ogt_vox_cam; // the cameras for this scene
    sun:              *ogt_vox_sun; // sun - primary light at infinity
    anim_range_start: u32; // the start frame of the animation range for this scene (META chunk since 0.99.7.2)
    anim_range_end:   u32; // the end frame of the animation range for this scene (META chunk since 0.99.7.2)
}

// allocate memory function interface. pass in size, and get a pointer to memory with at least that size available.
ogt_vox_alloc_func :: #type (size: u64) -> *void #c_call;

// free memory function interface. pass in a pointer previously allocated and it will be released back to the system managing memory.
ogt_vox_free_func :: #type (ptr: *void) -> void #c_call;

// override the default scene memory allocator if you need to control memory precisely.
ogt_vox_set_memory_allocator :: (alloc_func: ogt_vox_alloc_func, free_func: ogt_vox_free_func) -> void #foreign ogt_vox "?ogt_vox_set_memory_allocator@@YAXP6APEAX_K@ZP6AXPEAX@Z@Z";
ogt_vox_malloc :: (size: u64) -> *void #foreign ogt_vox "?ogt_vox_malloc@@YAPEAX_K@Z";
ogt_vox_free :: (mem: *void) -> void #foreign ogt_vox "?ogt_vox_free@@YAXPEAX@Z";

// progress feedback function with option to cancel a ogt_vox_write_scene operation. Percentage complete is approximately given by: 100.0f * progress.
ogt_vox_progress_callback_func :: #type (progress: float, user_data: *void) -> bool #c_call;

// set the progress callback function and user data to pass to it
ogt_vox_set_progress_callback_func :: (progress_callback_func: ogt_vox_progress_callback_func, user_data: *void) -> void #foreign ogt_vox "?ogt_vox_set_progress_callback_func@@YAXP6A_NMPEAX@Z0@Z";

k_read_scene_flags_groups: u32 : 1 << 0; // if not specified, all instance transforms will be flattened into world space. If specified, will read group information and keep all transforms as local transform relative to the group they are in.
k_read_scene_flags_keyframes: u32 : 1 << 1; // if specified, all instances and groups will contain keyframe data.
k_read_scene_flags_keep_empty_models_instances: u32 : 1 << 2; // if specified, all empty models and instances referencing those will be kept rather than culled.
k_read_scene_flags_keep_duplicate_models: u32 : 1 << 3; // if specified, we do not de-duplicate models.

// creates a scene from a vox file within a memory buffer of a given size.
// you can destroy the input buffer once you have the scene as this function will allocate separate memory for the scene objecvt.
ogt_vox_read_scene :: (buffer: *u8, buffer_size: u32) -> *ogt_vox_scene #foreign ogt_vox "?ogt_vox_read_scene@@YAPEBUogt_vox_scene@@PEBEI@Z";

// just like ogt_vox_read_scene, but you can additionally pass a union of k_read_scene_flags
ogt_vox_read_scene_with_flags :: (buffer: *u8, buffer_size: u32, read_flags: u32) -> *ogt_vox_scene #foreign ogt_vox "?ogt_vox_read_scene_with_flags@@YAPEBUogt_vox_scene@@PEBEII@Z";

// destroys a scene object to release its memory.
ogt_vox_destroy_scene :: (scene: *ogt_vox_scene) -> void #foreign ogt_vox "?ogt_vox_destroy_scene@@YAXPEBUogt_vox_scene@@@Z";

// writes the scene to a new buffer and returns the buffer size. free the buffer with ogt_vox_free
ogt_vox_write_scene :: (scene: *ogt_vox_scene, buffer_size: *u32) -> *u8 #foreign ogt_vox "?ogt_vox_write_scene@@YAPEAEPEBUogt_vox_scene@@PEAI@Z";

// convert the camera into a transform
ogt_vox_camera_to_transform :: (camera: *ogt_vox_cam, transform: *ogt_vox_transform) -> void #foreign ogt_vox "?ogt_vox_camera_to_transform@@YAXPEBUogt_vox_cam@@PEAUogt_vox_transform@@@Z";

// merges the specified scenes together to create a bigger scene. Merged scene can be destroyed using ogt_vox_destroy_scene
// If you require specific colors in the merged scene palette, provide up to and including 255 of them via required_colors/required_color_count.
ogt_vox_merge_scenes :: (scenes: **ogt_vox_scene, scene_count: u32, required_colors: *ogt_vox_rgba, required_color_count: u32) -> *ogt_vox_scene #foreign ogt_vox "?ogt_vox_merge_scenes@@YAPEAUogt_vox_scene@@PEAPEBU1@IPEBUogt_vox_rgba@@I@Z";

// sample the model index for a given instance at the given frame
ogt_vox_sample_instance_model :: (instance: *ogt_vox_instance, frame_index: u32) -> u32 #foreign ogt_vox "?ogt_vox_sample_instance_model@@YAIPEBUogt_vox_instance@@I@Z";

// samples the transform for an instance at a given frame.
//   ogt_vox_sample_instance_transform_global returns the transform in world space (aka global)
//   ogt_vox_sample_instance_transform_local returns the transform relative to its parent group
ogt_vox_sample_instance_transform_global :: (instance: *ogt_vox_instance, frame_index: u32, scene: *ogt_vox_scene) -> ogt_vox_transform #foreign ogt_vox "?ogt_vox_sample_instance_transform_global@@YA?AUogt_vox_transform@@PEBUogt_vox_instance@@IPEBUogt_vox_scene@@@Z";
ogt_vox_sample_instance_transform_local :: (instance: *ogt_vox_instance, frame_index: u32) -> ogt_vox_transform #foreign ogt_vox "?ogt_vox_sample_instance_transform_local@@YA?AUogt_vox_transform@@PEBUogt_vox_instance@@I@Z";

// sample the transform for a group at a given frame
//  ogt_vox_sample_group_transform_global returns the transform in world space (aka global)
//  ogt_vox_sample_group_transform_local returns the transform relative to its parent group
ogt_vox_sample_group_transform_global :: (group: *ogt_vox_group, frame_index: u32, scene: *ogt_vox_scene) -> ogt_vox_transform #foreign ogt_vox "?ogt_vox_sample_group_transform_global@@YA?AUogt_vox_transform@@PEBUogt_vox_group@@IPEBUogt_vox_scene@@@Z";
ogt_vox_sample_group_transform_local :: (group: *ogt_vox_group, frame_index: u32) -> ogt_vox_transform #foreign ogt_vox "?ogt_vox_sample_group_transform_local@@YA?AUogt_vox_transform@@PEBUogt_vox_group@@I@Z";

#scope_file

ogt_vox :: #library,no_dll "win/ogt_vox";
