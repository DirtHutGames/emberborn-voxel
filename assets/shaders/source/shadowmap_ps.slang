struct PSInput {
    float4 position: SV_Position;
};

struct PSOutput {
    float4 color: SV_Target0;
};

struct PassConstants {
    float4x4 view_projection_matrix;
    float3 camera_position;
};

struct DrawConstants {
    uint point_light_texture;
};

[[vk::binding(0, 0)]]
ConstantBuffer<PassConstants> g_pass_consts;

[[vk::binding(0, 1)]]
Texture2D<float4> g_textures[];

[[vk::binding(0, 2)]]
SamplerState g_aniso_repeat_sampler;

[vk::push_constant]
DrawConstants g_draw_consts;

PSOutput main(PSInput input) {
    PSOutput output;

    output.color.a = 0.;

    return output;
}
