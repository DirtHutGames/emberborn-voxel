struct PSInput
{
	float4 position : SV_Position;
	float4 color : COLOR0;
	float2 texCoord : TEXCOORD0;
	nointerpolation uint textureIndex : TEXTURE_INDEX;
};

[[vk::binding(0, 0)]]
Texture2D<float4> g_Textures[];
[[vk::binding(0, 1)]]
SamplerState g_LinearRepeatSampler;

[shader("pixel")]
float4 main(PSInput input) : SV_Target0
{
	return input.color * g_Textures[input.textureIndex].Sample(g_LinearRepeatSampler, input.texCoord);
}