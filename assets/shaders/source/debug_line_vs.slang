import sgpu;
import bindless;

struct VSOutput {
    float4 position: SV_Position;
    float4 color: COLOR;
};

struct Vertex {
    float3 pos;
    float3 color;
}

struct Params {
    Vertex* vertices;

    float4x4 view_projection_matrix;
    float3 camera_position;
};

[vk::push_constant]
VertexParams<Params> params;

[shader("vertex")]
VSOutput main(uint vertex_id: SV_VertexID) {
    Params p = params.get();

    float3 pos = p.vertices[vertex_id].pos;
    float3 color = p.vertices[vertex_id].color;

    VSOutput output;

    output.position = mul(p.view_projection_matrix, float4(pos - p.camera_position, 1.));
    output.color = float4(color, 1.);

    return output;
}
