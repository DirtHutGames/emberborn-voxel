public uint popcount64(uint64_t mask) {
    uint a = countbits(uint(mask >> 0));
    uint b = countbits(uint(mask >> 32));
    return a + b;
}

public uint prefix_popcount64(uint64_t mask, uint width) {
    uint himask = uint(mask);
    uint count = 0;
    if (width >= 32) {
        count = countbits(himask);
        himask = uint(mask >> 32);
    }

    uint m = (1u << (width & 31u));
    count += countbits(himask & (m - 1u));
    return count;
}

public uint tzcnt64(uint64_t mask) {
    uint a = (uint(mask >> 0));
    uint b = (uint(mask >> 32));
    uint c = firstbitlow(a != 0 ? a : b);
    return a != 0 ? c : c + 32;
}

public void InterlockedSetBit(__ref uint64_t dest, uint index, bool value) {
    uint mask = 1 << (index & 31);
    uint* ptr = (uint*)&dest + (index / 32u);
    if (value) {
        InterlockedOr(*ptr, mask);
    } else {
        InterlockedAnd(*ptr, ~mask);
    }
}

public bool bit_test_half_64(uint64_t value, uint shift, uint mask) {
    //return (value >> shift & mask) != 0;
    uint low = shift < 32 ? uint(value) : uint(value >> 32);
    return (low >> (shift & 31) & mask) != 0;
}


[[vk::binding(0, 0)]] __DynamicResource g_textures[];

[[vk::binding(1, 0)]] __DynamicResource g_rw_textures[];

interface IImageDescriptor {
    static const bool is_writeable;
}

public struct ImageHandle<T: IImageDescriptor & __IDynamicResourceCastable> {
    uint descriptor_index;

    public property T Instance {
        [ForceInline]
        get { return (T.is_writeable ? g_rw_textures : g_textures)[descriptor_index].as<T>(); }
    }
}

__generic<E : ITexelElement, Shape : __ITextureShape, int is_array, int is_ms, int sample_count, int access, int is_shadow, int format>
extension _Texture<E, Shape, is_array, is_ms, sample_count, access, is_shadow, 0, format> : IImageDescriptor {
    static const bool is_writeable = access == 1;
};

__generic<E : ITexelElement, Shape : __ITextureShape, let format : int>
public extension ImageHandle<_Texture<E, Shape, 0, 0, 0, 1, 0, 0, format>> {
    typealias TextureType = _Texture<E, Shape, 0, 0, 0, 1, 0, 0, format>;

    [ForceInline]
    public E Load(vector<uint, Shape.dimensions> pos) {
        return Instance[pos];
    }
    [ForceInline]
    public void Store(vector<uint, Shape.dimensions> pos, E value) {
        Instance[pos] = value;
    }
}


public typealias TextureHandle2D<F: ITexelElement = float4> = ImageHandle<Texture2D<F>>;
public typealias TextureHandle3D<F: ITexelElement = float4> = ImageHandle<Texture3D<F>>;
public typealias ImageHandle2D<F: ITexelElement = float4> = ImageHandle<RWTexture2D<F>>;
public typealias ImageHandle3D<F: ITexelElement = float4> = ImageHandle<RWTexture3D<F>>;

public typealias RWTextureCube<F: ITexelElement = float4> = _Texture<F, __ShapeCube, 0, 0, 0, 1, 0, 0, 0>;

public typealias TextureHandleCube<F: ITexelElement = float4> = ImageHandle<TextureCube<F>>;
public typealias ImageHandleCube<F: ITexelElement = float4> = ImageHandle<RWTextureCube<F>>;

public struct BlueNoise {
    Texture2D<uint2> blue_noise;
    int3 tile_pos;
    uint sample_index;

    public __init(Texture2D<uint2> in_blue_noise, int2 sample_pos, uint frame_number, uint in_sample_index = 0) {
        blue_noise = in_blue_noise;
        tile_pos = int3(sample_pos, frame_number);
        sample_index = in_sample_index + (frame_number & ~63);
    }

    [__ref]
    public float2 get_sample() {
        float2 sample_offset = martin_r2(sample_index++);
        int2 pos = (tile_pos.xy + int2(sample_offset * 128)) & 127;
        pos.y += (tile_pos.z & 63) * 128;
        return (blue_noise[pos] + 0.5) / 256.;
    }
}

public float2 martin_r2(uint index) {
    return fract(index * float2(0.75487766624669276005, 0.56984029099805326591) + 0.5);
}

public float3 get_sphere_dir(float2 sample) {
    float a = sample.x * 6.283185307179586; // azimuth [0, 2π)
    float z = sample.y * 2 - 1;             // height [-1, 1]
    float sz = sqrt(1.0 - z * z);

    return float3(sin(a) * sz, -cos(a) * sz, z);
}

public float get_luminance(float3 color) {
    return dot(color, float3(0.299, 0.587, 0.114));
}