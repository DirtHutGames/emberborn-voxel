import "voxel_volume";
import "common";

struct Point_Light {
    float3 position;
    float3 color;
    float intensity;
    float radius;
}

struct Push_Consts {
    Voxel_Volume* volumes;
    Point_Light* point_lights;

    ImageHandle2D<float4> albedo_tex;
    ImageHandle2D<float4> irradiance_tex;
    ImageHandle2D<float> depth_tex;

    float4x4 proj_mat, inv_proj_mat;
    float3 origin_frac;
    int3 view_origin;

    TextureHandle2D<uint2> blue_noise_tex;

    uint frame_number;
    uint num_steady_frames;
    uint num_volumes;
    uint num_lights;
}

[vk::push_constant] Push_Consts g_push_consts;

[[vk::binding(0, 1)]]
SamplerState g_linear_sampler;

static int num_ray_steps = 0;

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
        num_ray_steps += test_hit.num_steps;

        if (volume_idx == 0) {
            hit = test_hit;
            volume = test_volume;
        }
        if (test_hit.missed) {
            continue;
        }
        if (hit.missed) {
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

    float3 irradiance = 0.;

    Hit_Result primary_ray = raycast(g_push_consts.volumes, g_push_consts.num_volumes, ray_pos, ray_dir, false);

    float3 albedo = 0.;
    float emission = 0.;

    if (!primary_ray.hit.missed) {
        Material material = primary_ray.hit_volume.palette[primary_ray.hit.material_id];
        emission = material.emission;
        albedo = material.color;

        // some basic ambient lighting
        irradiance += material.emission;
        g_push_consts.albedo_tex.Instance[pos] = pack_albedo(albedo, primary_ray.hit.normal, emission > 0.5);
        
        // trace a single ray directly to the sun, then one trace per point light.
        float3 sun_pos = float3(-10000, 5000, 10000);
        float3 secondary_ray_pos = primary_ray.hit.pos + primary_ray.hit.normal * 0.01;
        float3 secondary_ray_dir = normalize(sun_pos - (secondary_ray_pos));
        Hit_Result secondary_ray = raycast(g_push_consts.volumes, g_push_consts.num_volumes, secondary_ray_pos, secondary_ray_dir, true);
        if (secondary_ray.hit.missed) {
            irradiance += get_sky_color(secondary_ray_dir);
        }

        for (int light_index = 0; light_index < g_push_consts.num_lights; ++light_index) {
            Point_Light light = g_push_consts.point_lights[light_index];
            float distance = distance(secondary_ray_pos, light.position);
            if (distance > light.radius) {
                continue;
            }

            float3 secondary_ray_dir = normalize(light.position - secondary_ray_pos);
            Hit_Result secondary_ray = raycast(g_push_consts.volumes, g_push_consts.num_volumes, secondary_ray_pos, secondary_ray_dir, true);
            if (secondary_ray.hit.missed) {
                float attenuation = 1. / (distance * distance);
                float falloff_alpha = (distance / light.radius);
                // smooth falloff so the light attenuates evenly across the radius
                attenuation *= saturate(1 - (falloff_alpha * falloff_alpha));
                irradiance += (light.color * light.intensity) * attenuation;
            }
        }
    } else {
        irradiance = get_sky_color(ray_dir);
        g_push_consts.albedo_tex.Instance[pos] = float4(1.);
        g_push_consts.depth_tex.Instance[pos] = -1.;
    }

    g_push_consts.irradiance_tex.Instance[pos] = float4(irradiance, num_ray_steps);
}

float3 get_sky_color(float3 ray_dir) {
    float3 up = float3(0.0, 0.0, 1.0);

    float t = saturate(dot(ray_dir, up) * 0.5 + 0.5);

    float3 horizon_color = 0.3 * float3(2.1, 2, 3.0);
    float3 zenith_color  = 0.1 * float3(6.374, 7.1875, 6.875);

    t = smoothstep(0.0, 1.0, t);

    return lerp(horizon_color, zenith_color, t) / 10.;
}

void get_primary_ray(int2 screen_pos, out float3 ray_pos, out float3 ray_dir) {
    float2 pos = float2(screen_pos) + 0.5;
    // #todo: this is a sort-of TAA method but introduces some jitters.
    // I don't know if I like it.
    //if (g_push_consts.num_steady_frames > 0) {
    //    pos += (martin_r2(g_push_consts.num_steady_frames) - 0.5);
    //}
    float4 far = mul(g_push_consts.inv_proj_mat, float4(pos, 1, 1));
    ray_pos = g_push_consts.view_origin + g_push_consts.origin_frac;
    ray_dir = normalize(far.xyz / far.w);   
}
