struct PSInput {
    float4 position: SV_Position;
    float2 tex_coord: TEXCOORD;
    uint sprite_index: SPRITE_INDEX;
};

struct PSOutput {
    float4 color: SV_Target0;
};

struct PassConstants {
    float4x4 view_projection_matrix;
    float3 camera_position;
};

struct DrawConstants {
    uint spritesheet_index;
    uint sprite_extent;
};

[[vk::binding(0, 0)]]
ConstantBuffer<PassConstants> g_pass_consts;

[[vk::binding(0, 1)]]
Texture2D<float4> g_textures[];

[[vk::binding(0, 2)]]
SamplerState g_aniso_repeat_sampler;

[vk::push_constant]
DrawConstants g_draw_consts;

[shader("pixel")]
PSOutput main(PSInput input) {
    PSOutput output;

    const uint spritesheet_index = uint(g_draw_consts.spritesheet_index);

    uint width = 0;
    uint height = 0;
    uint levels = 0;
    g_textures[spritesheet_index].GetDimensions(0, width, height, levels);

    uint2 num_sprites = uint2(width, height) / uint2(g_draw_consts.sprite_extent, g_draw_consts.sprite_extent);

    float2 tile_size_uvs = float2(g_draw_consts.sprite_extent, g_draw_consts.sprite_extent) / float2(width, height);

    int x = input.sprite_index % num_sprites.x;
    int y = height / g_draw_consts.sprite_extent - 1 - int(input.sprite_index * g_draw_consts.sprite_extent) / width;

    float2 uv_start = tile_size_uvs * float2(x, y);

    float2 uvs = uv_start + input.tex_coord * tile_size_uvs;

    output.color = g_textures[spritesheet_index].SampleLevel(g_aniso_repeat_sampler, uvs, 0);

    return output;
}
