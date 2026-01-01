import sgpu;
import bindless;

struct VSOutput
{
	float4 position : SV_Position;
	float4 color : COLOR0;
	float2 tex_coord : TEXCOORD0;
};

struct Global_Params
{
	float2 scale;
	float2 translate;
};

struct Vertex {
	float2 pos;
	float2 uv;
	uint color;
};

struct Params
{
	Vertex* vertices;
	Global_Params* global;
};

[vk::push_constant]
VertexParams<Params> p;

float4 unpack(uint packed_color) {
	float r = float((packed_color >> 0) & 0xFF) / 255.0;
	float g = float((packed_color >> 8) & 0xFF) / 255.0;
	float b = float((packed_color >> 16) & 0xFF) / 255.0;
	float a = float((packed_color >> 24) & 0xFF) / 255.0;
	return float4(r,g,b,a);
}

[shader("vertex")]
VSOutput main(uint vertex_id : SV_VertexID) 
{
	Params p = p.get();
	Vertex v = p.vertices[vertex_id];

	VSOutput output;

	output.position = float4(v.pos * p.global.scale + p.global.translate, 0.0, 1.0);
	output.color = unpack(v.color);
	output.tex_coord = v.uv;

	return output;
}