Linear_Indexer :: struct($ShiftH: int, $ShiftV: int, Signed: bool) {
    SIZE_H : s32 : 1 << ShiftH;
    SIZE_V : s32 : 1 << ShiftV;
    MASK_H : s32 : SIZE_H - 1;
    MASK_V : s32 : SIZE_V - 1;
    MAX_AREA :: (1 << (ShiftH * 2 + ShiftV));

    SIZE :: Vector3i.{forward = SIZE_H, left = SIZE_H, up = SIZE_V};
    SHIFT :: Vector3i.{forward = ShiftH, left = ShiftH, up = ShiftV};

    MIN_POS : Vector3i : #run ifx Signed then (-SIZE / 2) else Vector3i.{0, 0, 0};
    MAX_POS : Vector3i : #run ifx Signed then (SIZE / 2 - 1) else SIZE;

    in_bounds :: (in_pos: Vector3i) -> bool {
        pos := in_pos;
        #if Signed then pos += SIZE / 2;
        return (pos.forward | pos.left).(s32) < SIZE_H && (pos.up).(s32) < SIZE_V;
    }

    get_index :: (forward: $T, left: T, up: T) -> T {
        return ((forward & MASK_H) | ((left & MASK_H) << ShiftH)) | ((up & MASK_V) << (ShiftH * 2));
    }

    get_index :: (pos: Vector3i) -> u32 {
        return cast,trunc(u32) get_index(pos.forward, pos.left, pos.up);
    }

    get_pos :: (index: $T, $Ret: Type = Vector3i) -> Ret {
        forward: T = index & xx MASK_H;
        right: T = (index >> ShiftH) & xx MASK_H;
        up: T = (index >> (ShiftH * 2)) & xx MASK_V;
        #if Signed {
            forward = sign_ext(ShiftH, forward);
        }
        return .{xx,trunc forward, xx,trunc right, xx,trunc up};
    }
}

get_linear_index :: (pos: Vector3u, size_h: u32, size_v: u32) -> u32 {
    return (pos.forward & (size_h - 1)) +
           (pos.left & (size_h - 1)) * size_h +
           (pos.up & (size_v - 1)) * (size_h * size_h);
}

get_linear_index :: (pos: Vector3i, size_h: s32, size_v: s32) -> s32 {
    return (pos.forward) +
           (pos.left) * size_h +
           (pos.up) * (size_h * size_h);
}

sign_ext :: ($bits: u32, val: $T) -> T {
    SIGN_MASK :: (cast(T) 1) << (bits - 1);
    return (val ^ SIGN_MASK) - SIGN_MASK;
}

// 64 bit mask of data[i] != 0.
pack_bits_64 :: (data: *u8) -> u64 {
    if USE_AVX512 {
        mask: u64;
        #asm AVX512F, AVX512BW {
            movdqu64 v:, [data];
            pxor a:, a, a;
            pcmpb m:, v, a, 4;
            kmovq mask, m;
        }
        return mask;
    }

    if USE_AVX2 {
        mask_low  : u32;
        mask_high : u32;

        #asm AVX, AVX2 {
            movdqu low_vec:, [data];
            movdqu high_vec:, [data + 32];

            pxor   a:, a, a;

            pcmpeqb low_vec, low_vec, a;        // (data[0..31] != 0 ? 0xFF : 0x00)
            pcmpeqb high_vec, high_vec, a;      // (data[32..63] != 0 ? 0xFF : 0x00)

            pmovmskb low:, low_vec;
            pmovmskb high:, high_vec;

            mov mask_low, low;
            mov mask_high, high;
        }

        result: u64 = ~0;
        result ^= mask_low;
        result ^= (cast(u64)mask_high) << 32;

        return result;
    } else {
        mask: u64 = 0;
        for 0..64-1 {
            bit: u64 = cast(u64)(data[it] != 0);
            mask |= bit << it;
        }
        return mask;
    }
} @NoProfile

floor :: (v: Vector3) -> Vector3i {
    return .{xx floor(v.x), xx floor(v.y), xx floor(v.z)};
}

ceil :: (v: Vector3) -> Vector3i {
    return .{xx ceil(v.x), xx ceil(v.y), xx ceil(v.z)};
}

#import "Bit_Operations";
