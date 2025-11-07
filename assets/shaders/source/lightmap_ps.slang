struct PSInput {
    float4 position: SV_Position;
    float2 tex_coord: TEXCOORD;
};

struct PSOutput {
    float4 color: SV_Target0;
};

struct PassConstants {
    float4x4 view_projection_matrix;
    float3 camera_position;
};

struct DrawConstants {
    float4 color;
    float2 position;
    float radius;
    float intensity;

    uint point_light_texture;
};

[[vk::binding(0, 0)]]
ConstantBuffer<PassConstants> g_pass_consts;

[[vk::binding(0, 1)]]
Texture2D<float4> g_textures[];

[[vk::binding(0, 2)]]
SamplerState g_point_clamp_sampler;

[vk::push_constant]
DrawConstants g_draw_consts;

PSOutput main(PSInput input) {
    PSOutput output;

    output.color.xyz = g_draw_consts.color.xyz * g_draw_consts.intensity * g_textures[g_draw_consts.point_light_texture].SampleLevel(g_point_clamp_sampler, input.tex_coord, 0).xyz;
    // clear the alpha back to 1 so we can re-draw shadowmaps for the next light
    output.color.a = 1.;

    return output;
}
