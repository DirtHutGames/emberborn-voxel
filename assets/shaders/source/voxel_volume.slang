import "common";

public static const uint BRICK_SIZE = 8u;

public static const uint NUM_SECTORS_H = 4096 / (BRICK_SIZE * 4);
public static const uint NUM_SECTORS_V = 2048 / (BRICK_SIZE * 4);

public static const uint GRID_SIZE_H = BRICK_SIZE * NUM_SECTORS_H * 4;
public static const uint GRID_SIZE_V = BRICK_SIZE * NUM_SECTORS_V * 4;

public static const uint BRICK_STRIDE = BRICK_SIZE * BRICK_SIZE * BRICK_SIZE;
public static const uint OCC_STRIDE = (BRICK_SIZE / 4) * (BRICK_SIZE / 4) * (BRICK_SIZE / 4);

public static const uint NUM_SECTORS = NUM_SECTORS_H * NUM_SECTORS_H * NUM_SECTORS_V;

public static const uint2 GRID_SIZE = uint2(GRID_SIZE_H, GRID_SIZE_V);

public struct SectorInfo {
    public uint32_t packed_data;

    public uint base_address() {
        return packed_data & ~15u;
    }

    public uint level_of_detail() {
        return packed_data & 3;
    }
    public uint brick_stride() {
        return BRICK_STRIDE >> (level_of_detail() * 3);
    }

    [__ref]
    public void send_request_if_unloaded() {
        if ((packed_data >> 2 & 1) != 0) return;
        InterlockedOr(packed_data, 1 << 2);
    }
};

public struct Voxel_Storage {
    public SectorInfo sectors[NUM_SECTORS];
    public uint64_t alloc_masks[NUM_SECTORS];
    public uint64_t sector_masks[NUM_SECTORS / 64];
    public uint8_t brick_voxel_data[];
};

public struct Voxel_Volume {
    public Voxel_Storage* storage;
    public uint64_t* occupancy;
    public Material* palette;

    public float4x4 volume_to_world;
    public float4x4 world_to_volume;

    public uint get_brick_voxel_id(uint addr, uint3 pos) {
        uint offset = get_linear_index(pos, BRICK_SIZE, BRICK_SIZE);
        return storage->brick_voxel_data[addr + offset];
    }
    public uint get_brick_addr(uint3 brick_pos) {
        uint sector_index = get_linear_index(brick_pos / 4, NUM_SECTORS_H, NUM_SECTORS_V);
        uint brick_index = get_linear_index(brick_pos, 4, 4);
        uint64_t alloc_mask = storage->alloc_masks[sector_index];

        if ((alloc_mask >> brick_index & 1) != 0) {
            SectorInfo sector = storage->sectors[sector_index];
            return sector.base_address() + prefix_popcount64(alloc_mask, brick_index) * sector.brick_stride();
        }
        return 0;
    }

    public uint64_t get_voxel_mask(uint3 pos) {
        uint address = get_brick_addr(pos / BRICK_SIZE);
        uint cell_offset = get_linear_index(pos / 4, BRICK_SIZE / 4, BRICK_SIZE / 4);
        return occupancy[(address / 64) + cell_offset];
    }

    public uint64_t get_brick_mask(uint3 sector_pos) {
        uint sector_index = get_linear_index(sector_pos, NUM_SECTORS_H, NUM_SECTORS_V);
        return storage->alloc_masks[sector_index];
    }

    public uint64_t get_sector_mask(uint3 sector_pos) {
        return storage->sector_masks[get_linear_index(sector_pos / 4, NUM_SECTORS_H / 4, NUM_SECTORS_V / 4)];
    }

    uint get_voxel_id(uint3 pos) {
        uint address = get_brick_addr(pos / BRICK_SIZE);
        if (address == 0) {
            return 0;
        }

        return get_brick_voxel_id(address,  pos);
    }

    public Hit_Info ray_cast(float3 ray_origin, float3 ray_dir, bool coarse) {
        float3 local_ray_origin = mul(world_to_volume, float4(ray_origin, 1.)).xyz;
        float3 local_ray_dir = normalize(mul(world_to_volume, float4(ray_dir, 0.)).xyz);

        Hit_Info hit = ray_cast_local(int3(floor(local_ray_origin)), frac(local_ray_origin), local_ray_dir, coarse);

        if (hit.missed) return hit;

        hit.pos = ray_origin + hit.dist * ray_dir;
        hit.normal = normalize(mul(volume_to_world, float4(hit.normal, 0.)).xyz);

        return hit;
    }

    public Hit_Info ray_cast_local(int3 volume_origin, float3 ray_origin, float3 ray_dir, bool coarse) {
        float3 inv_dir = 1.0 / ray_dir;
        float3 t_start = (step(0.0, ray_dir) - ray_origin) * inv_dir;

        // Ray sometimes get stuck when origin is at exact integer coords.
        // This hack doesn't seem to always work though.
        t_start += select(abs(t_start) < 0.001, 0.001, 0);

        float3 start_pos = clip_ray_to_aabb(ray_origin, ray_dir, -volume_origin -0.001, GRID_SIZE.xyx -volume_origin + 0.001);
        int3 voxel_pos = volume_origin + int3(floor(start_pos));

        float3 side_dist;
        int i = (coarse ? 80 : 256);

        int num_steps = 0;
        while (--i >= 0) {
            num_steps++;
            side_dist = t_start + float3(voxel_pos - volume_origin) * inv_dir;
            float tmin = min(min(side_dist.x, side_dist.y), side_dist.z);
            tmin = coarse ? tmin + 0.001 : bit_cast<float>(bit_cast<uint>(tmin) + 5);
            float3 cur_pos = ray_origin + tmin * ray_dir;

            voxel_pos = volume_origin + int3(floor(cur_pos));

            if (!check_bounds(voxel_pos, GRID_SIZE.x, GRID_SIZE.y)) { i = 0; }
            else if (!get_step_pos(voxel_pos, ray_dir, coarse && i < 60)) break;
        }

        Hit_Info hit;
        hit.material_id = 0;
        hit.num_steps = num_steps;

        if (i >= 0) {
            hit.material_id = get_voxel_id(voxel_pos);

            float tmin = min(min(side_dist.x, side_dist.y), side_dist.z);
            float3 cur_pos = ray_origin + tmin * ray_dir;
            hit.dist = tmin;
            hit.pos = cur_pos;

            bool3 sideMask = float3(tmin) >= side_dist;
            hit.face_uv = fract(select(sideMask.xy, cur_pos.zz, cur_pos.xy));
            hit.normal = select(sideMask, -sign(ray_dir), 0.0);
        }

        return hit;
    }

    public bool get_step_pos(inout int3 ipos, float3 dir, bool coarse) {
        uint3 pos = uint3(ipos);
        uint3 brick_pos = pos / BRICK_SIZE;
        uint3 sector_pos = pos / (BRICK_SIZE * 4);
        uint64_t occ_mask = get_brick_mask(sector_pos);

        uint mask_index = get_linear_index(brick_pos, 4, 4);
        int scale = BRICK_SIZE;

        if (bit_test_half_64(occ_mask, mask_index, 1) != 0) {
            occ_mask = get_voxel_mask(pos);
            mask_index = get_linear_index(pos, 4, 4);
            scale = 1;

            if (bit_test_half_64(occ_mask, mask_index, 1)) return false;
        } else if (occ_mask == 0) {
            occ_mask = get_sector_mask(sector_pos);
            mask_index = get_linear_index(sector_pos, 4, 4);
            scale = BRICK_SIZE * 4;
        }

        // Mask optimization
        uint dir_octant = (dir.x < 0 ? 0 : 1) + (dir.z < 0 ? 0 : 2) + (dir.y < 0 ? 0 : 4);
        occ_mask &= RayMaskOptimizationLUT[mask_index + dir_octant * 64];

        int lod = get_isotropic_lod(occ_mask, mask_index) * scale;

        if (coarse && lod < 4) {
            int3 occPos = tzcnt64(occ_mask) >> int3(0, 2, 4) & 3;
            ipos = (ipos & ~3) | occPos;
            return false;
        }
        ipos = align_to_cell_boundaries(ipos, dir, lod);
        return true;
    }

    static int get_isotropic_lod(uint64_t mask, uint index) {
        if (mask == 0) {
            return 4;
        }
        uint curr_mask = index < 32 ? uint(mask) : uint(mask >> 32);

        if ((curr_mask >> (index & 0b1010) & (0x00330033)) == 0) {
            return 2;
        }
        return 1;
    }
};

public struct Material {
    public uint2 data;

    public property float3 color {
        get {
            uint3 mask = uint3(31, 63, 31);
            float3 color = float3(data.xxx >> uint3(11, 5, 0) & mask) / float3(mask);
            return color * color; // srgb gamma
        }
    }

    public property float emission {
        get {
            return f16tof32(data.x >> 16);
        }
    }
};

public struct Albedo {
    public float3 color;
    public float3 normal;
    public bool emissive;
};

public static float4 pack_albedo(float3 color, float3 normal, bool emissive) {
    uint3 inorm = uint3(clamp(normal + 1, 0, 3));
    float w = float(inorm.x << 0 | inorm.y << 2 | inorm.z << 4 | (emissive ? 1 << 6 : 0)) / 255.;
    return float4(color, w);
}
public static Albedo unpack_albedo(float4 value) {
    Albedo result;
    result.color = value.rgb;

    uint wbits = uint(value.w * 255 + 0.5);
    result.normal = float3(wbits >> uint3(0, 2, 4) & 3u) - 1;
    result.emissive = (wbits >> 6 & 1) != 0;
    return result;
}

public struct Hit_Info {
    public float dist;
    public float3 pos;
    public float3 normal;
    public float2 face_uv;
    public uint material_id;
    public int num_steps;

    public property bool missed {
        get { return material_id == 0; }
    }
};

public uint3 get_pos_from_linear_index(uint index, uint size_h, uint size_v) {
    uint3 pos;
    pos.x = index % size_h;
    pos.y = (index / size_h) % size_h;
    pos.z = (index / size_h) / size_h;
    return pos;
}

public uint get_linear_index(uint3 pos, uint size_h, uint size_v) {
    return (pos.x & (size_h - 1)) +
            (pos.y & (size_h - 1)) * size_h +
            (pos.z & (size_v - 1)) * (size_h * size_h);
}

public float3 clip_ray_to_aabb(float3 origin, float3 dir, float3 bb_min, float3 bb_max) {
    float3 inv_dir = 1.0 / dir;
    float3 t1 = (bb_min - origin) * inv_dir;
    float3 t2 = (bb_max - origin) * inv_dir;
    float3 temp = t1;
    t1 = min(temp, t2);
    t2 = max(temp, t2);

    float tmin = max(t1.x, max(t1.y, t1.z));
    float tmax = min(t2.x, min(t2.y, t2.z));

    return tmin > 0 && tmin < tmax ? origin + dir * tmin : origin;
}

public int3 align_to_cell_boundaries(int3 pos, float3 dir, int cell_size) {
    int cell_mask = cell_size - 1;
    pos.x = dir.x < 0 ? (pos.x & ~cell_mask) : (pos.x | cell_mask);
    pos.y = dir.y < 0 ? (pos.y & ~cell_mask) : (pos.y | cell_mask);
    pos.z = dir.z < 0 ? (pos.z & ~cell_mask) : (pos.z | cell_mask);
    return pos;
}

public bool check_bounds(uint3 pos, uint size_h, uint size_v) {
    return (pos.x | pos.y) < size_h && pos.z < size_v;
}

public static const uint64_t RayMaskOptimizationLUT[] = {
    // Octant #0 (-1 -1 -1)
    0x0000000000000001ull, 0x0000000000000003ull, 0x0000000000000007ull, 0x000000000000000Full, 0x0000000000000011ull, 0x0000000000000033ull, 0x0000000000000077ull, 0x00000000000000FFull, 
    0x0000000000000111ull, 0x0000000000000333ull, 0x0000000000000777ull, 0x0000000000000FFFull, 0x0000000000001111ull, 0x0000000000003333ull, 0x0000000000007777ull, 0x000000000000FFFFull, 
    0x0000000000010001ull, 0x0000000000030003ull, 0x0000000000070007ull, 0x00000000000F000Full, 0x0000000000110011ull, 0x0000000000330033ull, 0x0000000000770077ull, 0x0000000000FF00FFull, 
    0x0000000001110111ull, 0x0000000003330333ull, 0x0000000007770777ull, 0x000000000FFF0FFFull, 0x0000000011111111ull, 0x0000000033333333ull, 0x0000000077777777ull, 0x00000000FFFFFFFFull, 
    0x0000000100010001ull, 0x0000000300030003ull, 0x0000000700070007ull, 0x0000000F000F000Full, 0x0000001100110011ull, 0x0000003300330033ull, 0x0000007700770077ull, 0x000000FF00FF00FFull, 
    0x0000011101110111ull, 0x0000033303330333ull, 0x0000077707770777ull, 0x00000FFF0FFF0FFFull, 0x0000111111111111ull, 0x0000333333333333ull, 0x0000777777777777ull, 0x0000FFFFFFFFFFFFull, 
    0x0001000100010001ull, 0x0003000300030003ull, 0x0007000700070007ull, 0x000F000F000F000Full, 0x0011001100110011ull, 0x0033003300330033ull, 0x0077007700770077ull, 0x00FF00FF00FF00FFull, 
    0x0111011101110111ull, 0x0333033303330333ull, 0x0777077707770777ull, 0x0FFF0FFF0FFF0FFFull, 0x1111111111111111ull, 0x3333333333333333ull, 0x7777777777777777ull, 0xFFFFFFFFFFFFFFFFull, 
    // Octant #1 (1 -1 -1)
    0x000000000000000Full, 0x000000000000000Eull, 0x000000000000000Cull, 0x0000000000000008ull, 0x00000000000000FFull, 0x00000000000000EEull, 0x00000000000000CCull, 0x0000000000000088ull, 
    0x0000000000000FFFull, 0x0000000000000EEEull, 0x0000000000000CCCull, 0x0000000000000888ull, 0x000000000000FFFFull, 0x000000000000EEEEull, 0x000000000000CCCCull, 0x0000000000008888ull, 
    0x00000000000F000Full, 0x00000000000E000Eull, 0x00000000000C000Cull, 0x0000000000080008ull, 0x0000000000FF00FFull, 0x0000000000EE00EEull, 0x0000000000CC00CCull, 0x0000000000880088ull, 
    0x000000000FFF0FFFull, 0x000000000EEE0EEEull, 0x000000000CCC0CCCull, 0x0000000008880888ull, 0x00000000FFFFFFFFull, 0x00000000EEEEEEEEull, 0x00000000CCCCCCCCull, 0x0000000088888888ull, 
    0x0000000F000F000Full, 0x0000000E000E000Eull, 0x0000000C000C000Cull, 0x0000000800080008ull, 0x000000FF00FF00FFull, 0x000000EE00EE00EEull, 0x000000CC00CC00CCull, 0x0000008800880088ull, 
    0x00000FFF0FFF0FFFull, 0x00000EEE0EEE0EEEull, 0x00000CCC0CCC0CCCull, 0x0000088808880888ull, 0x0000FFFFFFFFFFFFull, 0x0000EEEEEEEEEEEEull, 0x0000CCCCCCCCCCCCull, 0x0000888888888888ull, 
    0x000F000F000F000Full, 0x000E000E000E000Eull, 0x000C000C000C000Cull, 0x0008000800080008ull, 0x00FF00FF00FF00FFull, 0x00EE00EE00EE00EEull, 0x00CC00CC00CC00CCull, 0x0088008800880088ull, 
    0x0FFF0FFF0FFF0FFFull, 0x0EEE0EEE0EEE0EEEull, 0x0CCC0CCC0CCC0CCCull, 0x0888088808880888ull, 0xFFFFFFFFFFFFFFFFull, 0xEEEEEEEEEEEEEEEEull, 0xCCCCCCCCCCCCCCCCull, 0x8888888888888888ull, 
    // Octant #2 (-1 1 -1)
    0x0001000100010001ull, 0x0003000300030003ull, 0x0007000700070007ull, 0x000F000F000F000Full, 0x0011001100110011ull, 0x0033003300330033ull, 0x0077007700770077ull, 0x00FF00FF00FF00FFull, 
    0x0111011101110111ull, 0x0333033303330333ull, 0x0777077707770777ull, 0x0FFF0FFF0FFF0FFFull, 0x1111111111111111ull, 0x3333333333333333ull, 0x7777777777777777ull, 0xFFFFFFFFFFFFFFFFull, 
    0x0001000100010000ull, 0x0003000300030000ull, 0x0007000700070000ull, 0x000F000F000F0000ull, 0x0011001100110000ull, 0x0033003300330000ull, 0x0077007700770000ull, 0x00FF00FF00FF0000ull, 
    0x0111011101110000ull, 0x0333033303330000ull, 0x0777077707770000ull, 0x0FFF0FFF0FFF0000ull, 0x1111111111110000ull, 0x3333333333330000ull, 0x7777777777770000ull, 0xFFFFFFFFFFFF0000ull, 
    0x0001000100000000ull, 0x0003000300000000ull, 0x0007000700000000ull, 0x000F000F00000000ull, 0x0011001100000000ull, 0x0033003300000000ull, 0x0077007700000000ull, 0x00FF00FF00000000ull, 
    0x0111011100000000ull, 0x0333033300000000ull, 0x0777077700000000ull, 0x0FFF0FFF00000000ull, 0x1111111100000000ull, 0x3333333300000000ull, 0x7777777700000000ull, 0xFFFFFFFF00000000ull, 
    0x0001000000000000ull, 0x0003000000000000ull, 0x0007000000000000ull, 0x000F000000000000ull, 0x0011000000000000ull, 0x0033000000000000ull, 0x0077000000000000ull, 0x00FF000000000000ull, 
    0x0111000000000000ull, 0x0333000000000000ull, 0x0777000000000000ull, 0x0FFF000000000000ull, 0x1111000000000000ull, 0x3333000000000000ull, 0x7777000000000000ull, 0xFFFF000000000000ull, 
    // Octant #3 (1 1 -1)
    0x000F000F000F000Full, 0x000E000E000E000Eull, 0x000C000C000C000Cull, 0x0008000800080008ull, 0x00FF00FF00FF00FFull, 0x00EE00EE00EE00EEull, 0x00CC00CC00CC00CCull, 0x0088008800880088ull, 
    0x0FFF0FFF0FFF0FFFull, 0x0EEE0EEE0EEE0EEEull, 0x0CCC0CCC0CCC0CCCull, 0x0888088808880888ull, 0xFFFFFFFFFFFFFFFFull, 0xEEEEEEEEEEEEEEEEull, 0xCCCCCCCCCCCCCCCCull, 0x8888888888888888ull, 
    0x000F000F000F0000ull, 0x000E000E000E0000ull, 0x000C000C000C0000ull, 0x0008000800080000ull, 0x00FF00FF00FF0000ull, 0x00EE00EE00EE0000ull, 0x00CC00CC00CC0000ull, 0x0088008800880000ull, 
    0x0FFF0FFF0FFF0000ull, 0x0EEE0EEE0EEE0000ull, 0x0CCC0CCC0CCC0000ull, 0x0888088808880000ull, 0xFFFFFFFFFFFF0000ull, 0xEEEEEEEEEEEE0000ull, 0xCCCCCCCCCCCC0000ull, 0x8888888888880000ull, 
    0x000F000F00000000ull, 0x000E000E00000000ull, 0x000C000C00000000ull, 0x0008000800000000ull, 0x00FF00FF00000000ull, 0x00EE00EE00000000ull, 0x00CC00CC00000000ull, 0x0088008800000000ull, 
    0x0FFF0FFF00000000ull, 0x0EEE0EEE00000000ull, 0x0CCC0CCC00000000ull, 0x0888088800000000ull, 0xFFFFFFFF00000000ull, 0xEEEEEEEE00000000ull, 0xCCCCCCCC00000000ull, 0x8888888800000000ull, 
    0x000F000000000000ull, 0x000E000000000000ull, 0x000C000000000000ull, 0x0008000000000000ull, 0x00FF000000000000ull, 0x00EE000000000000ull, 0x00CC000000000000ull, 0x0088000000000000ull, 
    0x0FFF000000000000ull, 0x0EEE000000000000ull, 0x0CCC000000000000ull, 0x0888000000000000ull, 0xFFFF000000000000ull, 0xEEEE000000000000ull, 0xCCCC000000000000ull, 0x8888000000000000ull, 
    // Octant #4 (-1 -1 1)
    0x0000000000001111ull, 0x0000000000003333ull, 0x0000000000007777ull, 0x000000000000FFFFull, 0x0000000000001110ull, 0x0000000000003330ull, 0x0000000000007770ull, 0x000000000000FFF0ull, 
    0x0000000000001100ull, 0x0000000000003300ull, 0x0000000000007700ull, 0x000000000000FF00ull, 0x0000000000001000ull, 0x0000000000003000ull, 0x0000000000007000ull, 0x000000000000F000ull, 
    0x0000000011111111ull, 0x0000000033333333ull, 0x0000000077777777ull, 0x00000000FFFFFFFFull, 0x0000000011101110ull, 0x0000000033303330ull, 0x0000000077707770ull, 0x00000000FFF0FFF0ull, 
    0x0000000011001100ull, 0x0000000033003300ull, 0x0000000077007700ull, 0x00000000FF00FF00ull, 0x0000000010001000ull, 0x0000000030003000ull, 0x0000000070007000ull, 0x00000000F000F000ull, 
    0x0000111111111111ull, 0x0000333333333333ull, 0x0000777777777777ull, 0x0000FFFFFFFFFFFFull, 0x0000111011101110ull, 0x0000333033303330ull, 0x0000777077707770ull, 0x0000FFF0FFF0FFF0ull, 
    0x0000110011001100ull, 0x0000330033003300ull, 0x0000770077007700ull, 0x0000FF00FF00FF00ull, 0x0000100010001000ull, 0x0000300030003000ull, 0x0000700070007000ull, 0x0000F000F000F000ull, 
    0x1111111111111111ull, 0x3333333333333333ull, 0x7777777777777777ull, 0xFFFFFFFFFFFFFFFFull, 0x1110111011101110ull, 0x3330333033303330ull, 0x7770777077707770ull, 0xFFF0FFF0FFF0FFF0ull, 
    0x1100110011001100ull, 0x3300330033003300ull, 0x7700770077007700ull, 0xFF00FF00FF00FF00ull, 0x1000100010001000ull, 0x3000300030003000ull, 0x7000700070007000ull, 0xF000F000F000F000ull, 
    // Octant #5 (1 -1 1)
    0x000000000000FFFFull, 0x000000000000EEEEull, 0x000000000000CCCCull, 0x0000000000008888ull, 0x000000000000FFF0ull, 0x000000000000EEE0ull, 0x000000000000CCC0ull, 0x0000000000008880ull, 
    0x000000000000FF00ull, 0x000000000000EE00ull, 0x000000000000CC00ull, 0x0000000000008800ull, 0x000000000000F000ull, 0x000000000000E000ull, 0x000000000000C000ull, 0x0000000000008000ull, 
    0x00000000FFFFFFFFull, 0x00000000EEEEEEEEull, 0x00000000CCCCCCCCull, 0x0000000088888888ull, 0x00000000FFF0FFF0ull, 0x00000000EEE0EEE0ull, 0x00000000CCC0CCC0ull, 0x0000000088808880ull, 
    0x00000000FF00FF00ull, 0x00000000EE00EE00ull, 0x00000000CC00CC00ull, 0x0000000088008800ull, 0x00000000F000F000ull, 0x00000000E000E000ull, 0x00000000C000C000ull, 0x0000000080008000ull, 
    0x0000FFFFFFFFFFFFull, 0x0000EEEEEEEEEEEEull, 0x0000CCCCCCCCCCCCull, 0x0000888888888888ull, 0x0000FFF0FFF0FFF0ull, 0x0000EEE0EEE0EEE0ull, 0x0000CCC0CCC0CCC0ull, 0x0000888088808880ull, 
    0x0000FF00FF00FF00ull, 0x0000EE00EE00EE00ull, 0x0000CC00CC00CC00ull, 0x0000880088008800ull, 0x0000F000F000F000ull, 0x0000E000E000E000ull, 0x0000C000C000C000ull, 0x0000800080008000ull, 
    0xFFFFFFFFFFFFFFFFull, 0xEEEEEEEEEEEEEEEEull, 0xCCCCCCCCCCCCCCCCull, 0x8888888888888888ull, 0xFFF0FFF0FFF0FFF0ull, 0xEEE0EEE0EEE0EEE0ull, 0xCCC0CCC0CCC0CCC0ull, 0x8880888088808880ull, 
    0xFF00FF00FF00FF00ull, 0xEE00EE00EE00EE00ull, 0xCC00CC00CC00CC00ull, 0x8800880088008800ull, 0xF000F000F000F000ull, 0xE000E000E000E000ull, 0xC000C000C000C000ull, 0x8000800080008000ull, 
    // Octant #6 (-1 1 1)
    0x1111111111111111ull, 0x3333333333333333ull, 0x7777777777777777ull, 0xFFFFFFFFFFFFFFFFull, 0x1110111011101110ull, 0x3330333033303330ull, 0x7770777077707770ull, 0xFFF0FFF0FFF0FFF0ull, 
    0x1100110011001100ull, 0x3300330033003300ull, 0x7700770077007700ull, 0xFF00FF00FF00FF00ull, 0x1000100010001000ull, 0x3000300030003000ull, 0x7000700070007000ull, 0xF000F000F000F000ull, 
    0x1111111111110000ull, 0x3333333333330000ull, 0x7777777777770000ull, 0xFFFFFFFFFFFF0000ull, 0x1110111011100000ull, 0x3330333033300000ull, 0x7770777077700000ull, 0xFFF0FFF0FFF00000ull, 
    0x1100110011000000ull, 0x3300330033000000ull, 0x7700770077000000ull, 0xFF00FF00FF000000ull, 0x1000100010000000ull, 0x3000300030000000ull, 0x7000700070000000ull, 0xF000F000F0000000ull, 
    0x1111111100000000ull, 0x3333333300000000ull, 0x7777777700000000ull, 0xFFFFFFFF00000000ull, 0x1110111000000000ull, 0x3330333000000000ull, 0x7770777000000000ull, 0xFFF0FFF000000000ull,
    0x1100110000000000ull, 0x3300330000000000ull, 0x7700770000000000ull, 0xFF00FF0000000000ull, 0x1000100000000000ull, 0x3000300000000000ull, 0x7000700000000000ull, 0xF000F00000000000ull,
    0x1111000000000000ull, 0x3333000000000000ull, 0x7777000000000000ull, 0xFFFF000000000000ull, 0x1110000000000000ull, 0x3330000000000000ull, 0x7770000000000000ull, 0xFFF0000000000000ull,
    0x1100000000000000ull, 0x3300000000000000ull, 0x7700000000000000ull, 0xFF00000000000000ull, 0x1000000000000000ull, 0x3000000000000000ull, 0x7000000000000000ull, 0xF000000000000000ull,
    // Octant #7 (1 1 1)
    0xFFFFFFFFFFFFFFFFull, 0xEEEEEEEEEEEEEEEEull, 0xCCCCCCCCCCCCCCCCull, 0x8888888888888888ull, 0xFFF0FFF0FFF0FFF0ull, 0xEEE0EEE0EEE0EEE0ull, 0xCCC0CCC0CCC0CCC0ull, 0x8880888088808880ull, 
    0xFF00FF00FF00FF00ull, 0xEE00EE00EE00EE00ull, 0xCC00CC00CC00CC00ull, 0x8800880088008800ull, 0xF000F000F000F000ull, 0xE000E000E000E000ull, 0xC000C000C000C000ull, 0x8000800080008000ull, 
    0xFFFFFFFFFFFF0000ull, 0xEEEEEEEEEEEE0000ull, 0xCCCCCCCCCCCC0000ull, 0x8888888888880000ull, 0xFFF0FFF0FFF00000ull, 0xEEE0EEE0EEE00000ull, 0xCCC0CCC0CCC00000ull, 0x8880888088800000ull, 
    0xFF00FF00FF000000ull, 0xEE00EE00EE000000ull, 0xCC00CC00CC000000ull, 0x8800880088000000ull, 0xF000F000F0000000ull, 0xE000E000E0000000ull, 0xC000C000C0000000ull, 0x8000800080000000ull,
    0xFFFFFFFF00000000ull, 0xEEEEEEEE00000000ull, 0xCCCCCCCC00000000ull, 0x8888888800000000ull, 0xFFF0FFF000000000ull, 0xEEE0EEE000000000ull, 0xCCC0CCC000000000ull, 0x8880888000000000ull,
    0xFF00FF0000000000ull, 0xEE00EE0000000000ull, 0xCC00CC0000000000ull, 0x8800880000000000ull, 0xF000F00000000000ull, 0xE000E00000000000ull, 0xC000C00000000000ull, 0x8000800000000000ull,
    0xFFFF000000000000ull, 0xEEEE000000000000ull, 0xCCCC000000000000ull, 0x8888000000000000ull, 0xFFF0000000000000ull, 0xEEE0000000000000ull, 0xCCC0000000000000ull, 0x8880000000000000ull, 
    0xFF00000000000000ull, 0xEE00000000000000ull, 0xCC00000000000000ull, 0x8800000000000000ull, 0xF000000000000000ull, 0xE000000000000000ull, 0xC000000000000000ull, 0x8000000000000000ull, 
};
