struct VSInput {
    float3 vertex_pos: VERTEX_POSITION;
    float3 color: COLOR;
};

struct VSOutput {
    float4 position: SV_Position;
    float4 color: COLOR;
};

struct Push_Consts {
    float4x4 view_projection_matrix;
    float3 camera_position;
};

[vk::push_constant] Push_Consts g_push_consts;

[shader("vertex")]
VSOutput main(VSInput input) {
    VSOutput output = (VSOutput)0;

    output.position = mul(g_push_consts.view_projection_matrix, float4(input.vertex_pos - g_push_consts.camera_position, 1.));
    output.color = float4(input.color, 1.);

    return output;
}
