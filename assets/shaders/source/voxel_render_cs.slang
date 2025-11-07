import "voxel_volume";
import "common";

struct Push_Consts {
    Voxel_Volume* volumes;

    ImageHandle2D<float4> albedo_tex;
    ImageHandle2D<float4> irradiance_tex;
    ImageHandle2D<float> depth_tex;

    uint max_bounces;

    float4x4 proj_mat, inv_proj_mat;
    float3 origin_frac;
    int3 view_origin;

    TextureHandle2D<uint2> blue_noise_tex;

    uint frame_number;
    uint num_steady_frames;
    uint num_volumes;
}

[vk::push_constant] Push_Consts g_push_consts;

[[vk::binding(0, 1)]]
SamplerState g_linear_sampler;


struct Hit_Result {
    Hit_Info hit;
    Voxel_Volume hit_volume;
};

Hit_Result raycast(Voxel_Volume* volumes, int num_volumes, float3 ray_pos, float3 ray_dir, bool coarse) {
    Hit_Info hit;
    Voxel_Volume volume;

    for (int volume_idx = 0; volume_idx < num_volumes; ++volume_idx) {
        Voxel_Volume test_volume = g_push_consts.volumes[volume_idx];

        Hit_Info test_hit = test_volume.ray_cast(ray_pos, ray_dir, coarse);

        if (volume_idx == 0) {
            hit = test_hit;
            volume = test_volume;
        }
        if (test_hit.Miss) {
            continue;
        }
        if (hit.Miss) {
            hit = test_hit;
            volume = test_volume;
        }
        if (test_hit.dist < hit.dist) {
            hit = test_hit;
            volume = test_volume;
        }
    }

    Hit_Result hit_result;
    hit_result.hit = hit;
    hit_result.hit_volume = volume;

    return hit_result;
}

[numthreads(8, 8)]
void main(uint2 pos: SV_DispatchThreadID) {
    float3 ray_dir, ray_pos;
    get_primary_ray(pos, ray_pos, ray_dir);

    var blue_noise = BlueNoise(g_push_consts.blue_noise_tex.Instance, pos, g_push_consts.frame_number);

    float3 irradiance = g_push_consts.max_bounces == 0 ? 1. : 0.;

    float3 throughput = 1.;

    int num_iters = 0;
    for (int bounce = 0; bounce <= g_push_consts.max_bounces; ++bounce) {
        Hit_Result hit_result = raycast(g_push_consts.volumes, g_push_consts.num_volumes, ray_pos, ray_dir, bounce != 0);
        Voxel_Volume volume = hit_result.hit_volume;
        Hit_Info hit = hit_result.hit;

        num_iters = hit.num_iters;

        float3 albedo;
        float emission;

        if (!hit.Miss) {
            Material material = volume.palette[hit.material_id];
            albedo = material.color;
            emission = material.emission;
        }

        if (bounce == 0) {
            if (hit.Miss) {
                g_push_consts.albedo_tex.Instance[pos] = float4(1.);
                irradiance = get_sky_color(ray_dir, true);
                g_push_consts.depth_tex.Instance[pos] = -1.;
                break;
            }
            if (g_push_consts.max_bounces == 0) {
                // fake lighting with 0 bounces so things are visible.
                irradiance *= hit.normal.x != 0 ? 0.8 :
                                hit.normal.y != 0 ? 0.5 :
                                hit.normal.z < 0 ? 0.3 : 1.;
            }
            g_push_consts.albedo_tex.Instance[pos] = pack_albedo(albedo, hit.normal, emission > 0.5);

            float4 proj_pos = mul(g_push_consts.proj_mat, float4(hit.pos - g_push_consts.view_origin, 1.));
            float depth = proj_pos.z / proj_pos.w;
            g_push_consts.depth_tex.Instance[pos] = depth;
        } else {
            if (hit.Miss) {
                irradiance += get_sky_color(ray_dir, false) * throughput;
                break;
            }
            throughput *= albedo;
        }

        irradiance += throughput * emission;
        ray_dir = normalize(hit.normal + get_sphere_dir(blue_noise.get_sample()));
        ray_pos = hit.pos + hit.normal * 0.01;
    }

    g_push_consts.irradiance_tex.Instance[pos] = float4(irradiance, num_iters);
}

float3 get_sky_color(float3 ray_dir, bool is_primary) {
    float3 up = float3(0.0, 0.0, 1.0);

    float t = saturate(dot(ray_dir, up) * 0.5 + 0.5);

    float3 horizon_color = 0.3 * float3(2.1, 2, 3.0);
    float3 zenith_color  = 0.1 * float3(6.374, 7.1875, 6.875);

    t = smoothstep(0.0, 1.0, t);

    return lerp(horizon_color, zenith_color, t);
}

void get_primary_ray(int2 screen_pos, out float3 ray_pos, out float3 ray_dir) {
    float2 pos = float2(screen_pos) + 0.5;
    if (g_push_consts.num_steady_frames > 0) {
        pos += (martin_r2(g_push_consts.num_steady_frames) - 0.5);
    }
    float4 far = mul(g_push_consts.inv_proj_mat, float4(pos, 1, 1));
    ray_pos = g_push_consts.view_origin + g_push_consts.origin_frac;
    ray_dir = normalize(far.xyz / far.w);   
}
