ENABLE_ENSURE :: true;
RHI_VALIDATION :: false;
VULKAN_DEBUG :: false;

USE_AVX2 := false;
USE_AVX512 := false;


offset_of :: ($T: Type, $member: string) -> int {
    for type_info(T).members {
        if it.name == member return it.offset_in_bytes;
    }

    assert(false, "Type '%' does not have member '%'", T, member);
    return -1;
}

test_flag_bit :: inline (flags: $T, bit: T) -> bool {
    return (flags & bit) == bit;
}

set_bitfield :: (bitfield: *$T, val: T, $$offset: T, $$bits: T) {
    mask: T = (1 << bits) - 1;
    temp := bitfield.*;
    temp &= ~(mask << offset);
    temp |= (val << offset);
    bitfield.* = temp;
}

ctz :: inline (x: u64) -> s32 {
    result := bit_scan_forward(x);
    if result == 0  return 64;
    return result-1;
}

count_leading_zero_bits :: inline (x: u64) -> u8 {
    n: u8 = ---;
    #if CPU == .X64 {
        #asm {
            lzcnt n, x;
        }
    } else {
        if x == 0 return(64);
        n = 0;
        if x <= 0x00000000FFFFFFFF { n = n + 32; x = x << 32; }
        if x <= 0x0000FFFFFFFFFFFF { n = n + 16; x = x << 16; }
        if x <= 0x00FFFFFFFFFFFFFF { n = n +  8; x = x <<  8; }
        if x <= 0x0FFFFFFFFFFFFFFF { n = n +  4; x = x <<  4; }
        if x <= 0x3FFFFFFFFFFFFFFF { n = n +  2; x = x <<  2; }
        if x <= 0x7FFFFFFFFFFFFFFF { n = n +  1; }
    }
    return n;
}

get_bitfield :: inline (bitfield: $T, $$offset: T, $$bits: T) -> T {
    mask: T = (1 << bits) - 1;
    return (bitfield & mask) >> offset;
}

array_zero :: inline (arr: [] $T) {
    memset(arr.data, 0, arr.count * size_of(T));
}

/**
 * Forget an array's allocation and data without deallocating anything.
 * This is useful when the array is backed by an arena which will reset memory independently.
 */
array_forget :: (arr: *[..] $T) {
    arr.data = null;
    arr.count = 0;
    arr.allocated = 0;
}

array_append :: (arr: *[..] $T, to_append: [] T) {
    for val : to_append {
        array_add(arr, val);
    }
}

has_note :: (ti: *Type_Info_Struct, note: string) -> bool {
    for ti.notes  if it == note  return true;
    return false;
}

member_has_note :: (ti: *Type_Info_Struct, note: string) -> bool {
    for * ti.members if has_note(it, note) then return true;
    return false;
}

has_note :: (ti: Type_Info_Struct_Member, note: string) -> bool {
    for ti.notes  if it == note  return true;
    return false;
}

has_any_note :: (ti: Type_Info_Struct_Member, notes: [] string) -> bool {
    for note : notes for ti.notes  if it == note  return true;
    return false;
}

view_of_c_string :: (c_string : *s8) -> string {
    ret : string;

    if (c_string == null)
    {
        return ret;
    }

    ret.data = xx c_string;
    ret.count = c_style_strlen(xx c_string);
    return ret;
}


array_find :: (arr: [] $T, val: T, pred: (a: T, b: T) -> bool) -> bool, s64 {
    for v : arr if pred(v, val) then return true, it_index;
    return false, -1;
}

scoped_guard :: (flag: *bool, value: bool) #expand {
    old := << flag;
    flag.* = value;
    `defer flag.* = old;
}

TempNew :: ($T: Type, $initialized := true) -> *T {
    memory := talloc(size_of(T));

    // Since New gets called a lot, we just roll Initialize() into here, so that
    // we don't kick off so many extra polymorphs.
    #if initialized {
        ini :: initializer_of(T);

        #if ini  inline ini(memory);
        else     memset(memory, 0, size_of(T));
    }

    return cast(*T) memory;
}

#if ENABLE_ENSURE {
    ensure :: (val: bool, msg: string = "", args: ..Any) -> bool {
        if !val {
            log_error("Ensure condition failed: %", tprint(msg, ..args));
            debug_break();
        }
        return val;
    }
} else {
    ensure :: inline (val: bool, msg: string = "", args: ..Any) -> bool { return val; }
}

unreachable :: inline () {
    debug_break();
}

todo :: inline () {
    debug_break();
}

Bit_Iter :: struct {
    val: u64;
}

for_expansion :: (iter: Bit_Iter, body: Code, flags: For_Flags) #expand {
    mask := iter.val;
    `it : u32 = 0;
    `it_index := 0;

    REVERSE :: cast(bool) (flags & .REVERSE);
    #if REVERSE {
        #assert(!REVERSE, "reverse iteration on bits is not yet working.");
        while (mask != 0) {
            bit := 31 - count_leading_zero_bits(mask);
            it = xx bit;

            defer mask &= cast,trunc(u64) ~(1 << bit);
            defer `it_index += 1;

            #insert body;
        }
    } else {
        while (mask != 0) {
            bit := ctz(mask);
            it = xx bit;

            defer mask &= mask - 1;
            defer `it_index += 1;

            #insert body;
        }
    }
}

sbprint :: print_to_builder;
