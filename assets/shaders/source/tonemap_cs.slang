import common;
import sgpu;
import bindless;

struct Params {
    uint2 resolution;
    float2 texel_size;
    TextureHandle2D<float4> color;
    TextureHandle2D<float4> irradiance;
    RWTextureHandle2D<float4> output;
};


[vk::push_constant]
ComputeParams<Params> params;

float3 aces_approx(float3 v) {
    v *= 0.6f;
    float a = 2.51f;
    float b = 0.03f;
    float c = 2.43f;
    float d = 0.59f;
    float e = 0.14f;
    return clamp((v*(a*v+b))/(v*(c*v+d)+e), 0.0f, 1.0f);
}

[numthreads(8, 8, 1)]
void main(uint3 thread_id: SV_DispatchThreadID) {
    Params p = params.get();

    float3 scene_color = p.color.Instance.Load(int3(thread_id.xy, 0)).rgb;
    float3 irradiance = p.irradiance.Instance.Load(int3(thread_id.xy, 0)).rgb;

    float3 color = scene_color * irradiance;
    color *= 0.48;
    color = aces_approx(color);
    color = pow(color, 0.45);

    p.output.Instance[thread_id.xy] = float4(color, 1.f);
}
