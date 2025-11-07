import "common";
import "voxel_volume";

struct PassConstants {
    ImageHandle2D<float4> albedo_tex, prev_albedo_tex;
    ImageHandle2D<float4> irradiance_tex, prev_irradiance_tex;
    ImageHandle2D<float> depth_tex, prev_depth_tex;
    ImageHandle2D<float2> moments_tex, prev_moments_tex;
    ImageHandle2D<uint> history_len_tex;

    float4x4 proj_mat, history_proj_mat;
    float4x4 inv_proj_mat, history_inv_proj_mat;
    float3 origin_delta;

    uint num_steady_frames;
};

[[vk::binding(0, 1)]]
ConstantBuffer<PassConstants> g_push_consts;


[numthreads(8, 8, 1)]
void main(int2 pos: SV_DispatchThreadID) {
    if (g_push_consts.num_steady_frames > 0) {
        static_accumulate(pos);
        g_push_consts.moments_tex.Instance[pos] = float2(0);
        return;
    }

    if (!reproject(pos)) {
        g_push_consts.history_len_tex.Instance[pos] = 0;
        g_push_consts.moments_tex.Instance[pos] = float2(0);
    }
}

void static_accumulate(int2 pos) {
    uint history_len = g_push_consts.history_len_tex.Instance[pos] + 1;
    float weight = 1. / history_len;
    g_push_consts.history_len_tex.Instance[pos] = min(255, history_len);

    float4 prev_irr = g_push_consts.prev_irradiance_tex.Instance[pos];
    float4 irr = g_push_consts.irradiance_tex.Instance[pos];
    g_push_consts.irradiance_tex.Instance[pos] = lerp(prev_irr, irr, weight);

    float4 prev_albedo = g_push_consts.prev_albedo_tex.Instance[pos];
    float4 albedo = g_push_consts.albedo_tex.Instance[pos];
    g_push_consts.albedo_tex.Instance[pos] = lerp(prev_albedo, albedo, weight);
}

bool reproject(int2 pos) {
    float depth = g_push_consts.depth_tex.Instance[pos];
    if (depth <= 0) return false;

    float3 world_pos = get_world_pos(pos, depth, g_push_consts.inv_proj_mat);
    float2 prev_pos = get_history_pos(world_pos);
    int2 prev_pos_i = int2(prev_pos);
    float2 prev_pos_f = fract(prev_pos);

    if (!check_bounds(prev_pos_i)) return false;

    Albedo curr_albedo = unpack_albedo(g_push_consts.albedo_tex.Instance[pos]);
    float wsum = 0.;
    float3 prev_irradiance = float3(0);
    float2 prev_moments = float2(0);
    uint history_len = g_push_consts.history_len_tex.Instance[pos];

    for (int i = 0; i < 4; ++i) {
        int2 sample_pos = prev_pos_i + int2(i & 1, i >> 1);
        if (!is_valid_sample(sample_pos, world_pos, curr_albedo)) continue;

        float w = ((i & 1) != 0 ? prev_pos_f.x : 1.0 - prev_pos_f.x) * 
                  ((i >> 1) != 0 ? prev_pos_f.y : 1.0 - prev_pos_f.y);

        prev_irradiance += g_push_consts.prev_irradiance_tex.Instance[sample_pos].rgb * w;
        prev_moments += g_push_consts.prev_moments_tex.Instance[sample_pos].rg * w;
        wsum += w;

        history_len = min(history_len, g_push_consts.history_len_tex.Instance[sample_pos].r + 1);
    }

    if (wsum < 0.001) return false;

    prev_irradiance /= wsum;
    prev_moments /= wsum;

    float blend_factor = 1. / (history_len + 1);

    float4 curr_irradiance = g_push_consts.irradiance_tex.Instance[pos];
    float3 new_irradiance = lerp(prev_irradiance, curr_irradiance.rgb, blend_factor);

    float luma = get_luminance(new_irradiance);
    float2 curr_moments = float2(luma, luma * luma);
    float2 new_moments = lerp(prev_moments, curr_moments, max(0.5, blend_factor));
    g_push_consts.moments_tex.Instance[pos] = new_moments;

    float variance = max(0., new_moments.y - new_moments.x * new_moments.x);
    g_push_consts.irradiance_tex.Instance[pos] = float4(new_irradiance, variance);

    history_len = min(history_len + 1, 64);
    g_push_consts.history_len_tex.Instance[pos] = uint8_t(history_len);

    return true;
}

bool is_valid_sample(int2 sample_pos, float3 center_world_pos, Albedo center_surface) {
    Albedo sample_surface = unpack_albedo(g_push_consts.prev_albedo_tex.Instance[sample_pos]);
    if (dot(center_surface.normal, sample_surface.normal) < 0.5 || center_surface.emissive != sample_surface.emissive) return false;

    float sample_depth = g_push_consts.prev_depth_tex.Instance[sample_pos].r;
    if (sample_depth <= 0.) return false;
    float3 sample_world_pos = get_world_pos(sample_pos, sample_depth, g_push_consts.history_inv_proj_mat);

    float plane_dist = abs(dot(center_world_pos - sample_world_pos + g_push_consts.origin_delta, center_surface.normal));

    if (plane_dist > 6.) return false;

    return true;
}

float3 get_world_pos(int2 screen_pos, float depth, float4x4 inv_proj) {
    float4 world_pos = mul(inv_proj, float4(screen_pos, depth, 1.));
    return world_pos.xyz / world_pos.w;
}

float2 get_history_pos(float3 world_pos) {
    float4 prev_ndc = mul(g_push_consts.history_proj_mat, float4(world_pos + g_push_consts.origin_delta, 1.));
    float2 prev_uv = prev_ndc.xy / prev_ndc.w;
    prev_uv = prev_uv * 0.5 + 0.5;
    return prev_uv * get_render_size();
}

bool check_bounds(int2 pos) {
    return all(uint2(pos) < get_render_size());
}

uint2 get_render_size() {
    uint width, height;
    g_push_consts.albedo_tex.Instance.GetDimensions(width, height);
    return uint2(width, height);
}
