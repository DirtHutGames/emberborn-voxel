// Implementaation of Andrew Reece’s Xar (Exponential Array) data structure from Better Software Conference 2025.
// (@ToDo: Add link to his talk once it is available online.)
//
// It offers stable pointers, straight-forward iteration, and constant-time random element access.
// The disadvantage is that its maximum capacity is defined at compile-time, but you can easily set it to "more elements than you will ever need" while only marginally increasing the Xar’s header size.
//
// Elements are stored in chunks which double in capacity after the second chunk. (So they have capacity a, a, 2*a, 4*a, 8*a, ...)
// Initial chunk size is 1<<first_chunk_size_shift.
//
// The total number of chunks is limited to max_chunks, limiting the total number of elements to
// (1<<first_chunk_size_shift) * (1<<(max_chunks-1)) = 2^(first_chunk_size_shift + max_chunks - 1).
// So Xar(int, 3, 4) will be able to store 2^(3+4-1) = 2^6 = 64 elements.

Xar :: struct (Element_Type: Type, first_chunk_size_shift: u8 = 3, max_chunks: int = 32) {
    count:     s64;
    chunks:    [max_chunks] *Element_Type;
    allocator: Allocator;

    // Only used for quick_sort_iter right now, but it makes enough of a speed difference to keep it.
    Iterator :: struct {
        it_index: int;
        index_in_chunk: int;
        chunk_cap: int;
        chunk_pointer: **Element_Type;
    }
}

xar_reset :: (using array: *Xar) {
    // if the xar is using the arena allocator we should not free the chunks individually
    if array.allocator.proc != arena_allocator_proc {
        for chunks {
            free(it,, allocator);
        }
    }
    memset(chunks.data, 0, max_chunks * size_of(*void));
    count = 0;
}

xar_reset_keeping_memory :: (using xar: *Xar) {
    count = 0;
}

xar_add :: (using array: *Xar) -> *array.Element_Type {
    if !allocator.proc remember_allocators(array);

    chunk_index, index_in_chunk, chunk_cap := xar_get_chunk_and_index(array, count);
    count += 1;
    if !chunks[chunk_index] {
        info := type_info(Element_Type);
        chunks[chunk_index] = cast (*Element_Type) alloc(chunk_cap * info.runtime_size,, allocator); // @ToDo: Alignment
    }

    slot := chunks[chunk_index] + index_in_chunk;
    return slot;
}

xar_add :: (using array: *Xar, el: array.Element_Type) -> *array.Element_Type {
    slot := xar_add(array);
    slot.* = el;
    return slot;
}

xar_append :: (using array: *Xar, other: Xar(array.Element_Type)) {
    for other {
        xar_add(array, it);
    }
}

// #TODO: this is horrible. #PERF
xar_resize :: (using array: *Xar, new_count: s64) {
    while array.count != new_count {
        _ := xar_add(array);
    }
}

flatten :: (using array: Xar) -> [..] array.Element_Type {
    result: [..] array.Element_Type;
    array_resize(*result, array.count);
    for array {
        result[it_index] = it;
    }
    return result;
}

xar_unordered_remove :: (using array: *Xar, index: int) {
    assert(index < count);
    array.*[index] = array.*[count - 1];
    count -= 1;
}

for_expansion :: (using array: *$T/Xar, body: Code, flags: For_Flags) #expand {
    #assert(!(flags & .REVERSE)); // We don't handle the reverse flag yet. See Bucket_Array for how to do that.

    chunk_size := 1 << first_chunk_size_shift;
    `it_index := -1;
    for chunk, `chunk_index: chunks {
        for index_in_chunk: 0..chunk_size-1 {
            `it_index +=1;
            if `it_index == count {
                break chunk;
            }

            #if flags & .POINTER {
                `it := *chunk[index_in_chunk];
            } else {
                `it := chunk[index_in_chunk];
            }

            #insert (break=break chunk, remove={array.*[`it_index] = array.*[count - 1]; count -= 1; `it_index -= 1; index_in_chunk -= 1;}) body;
        }
        chunk_size <<= cast(s64)(`chunk_index > 0);
    }
}

operator *[] :: inline (using array: Xar, index: int) -> *array.Element_Type {
    chunk_index, index_in_chunk := xar_get_chunk_and_index(array, index);
    return *chunks[chunk_index][index_in_chunk];
}

xar_iterator :: inline (using array: *Xar, index: int) -> array.Iterator {
    chunk_index, index_in_chunk, chunk_cap := xar_get_chunk_and_index(array, index);
    return .{it_index = index, index_in_chunk = index_in_chunk, chunk_cap = chunk_cap, chunk_pointer = *chunks[chunk_index]};
}

xar_next :: (using array: *Xar, iterator: *array.Iterator) -> *array.Element_Type {
    if iterator.it_index == array.count return null;

    if !iterator.chunk_pointer {
        assert(iterator.it_index == 0);
        iterator.chunk_pointer = *chunks[0];
        iterator.chunk_cap = 1 << array.first_chunk_size_shift;
    } else {
        iterator.index_in_chunk += 1;
        if iterator.index_in_chunk >= iterator.chunk_cap {
            iterator.chunk_cap <<= cast(s64)(iterator.chunk_pointer > *chunks[0]);
            iterator.chunk_pointer += 1;
            iterator.index_in_chunk = 0;
        }
    }
    iterator.it_index += 1;

    return xar_get(array, iterator);
} @NoProfile

xar_prev :: (using array: *Xar, iterator: *array.Iterator) -> *array.Element_Type {
    if iterator.it_index == 0 return null;

    iterator.it_index -= 1;
    iterator.index_in_chunk -= 1;
    if iterator.index_in_chunk < 0 {
        iterator.chunk_pointer -= 1;
        iterator.chunk_cap >>= cast(s64)(iterator.chunk_pointer > *chunks[0]);
        iterator.index_in_chunk = iterator.chunk_cap - 1;
    }

    return xar_get(array, iterator);
} @NoProfile

xar_get :: inline (using array: *Xar, iterator: array.Iterator) -> *array.Element_Type {
    assert(iterator.chunk_pointer != null);
    return (iterator.chunk_pointer.*) + iterator.index_in_chunk;
}

pop :: inline (using array: *Xar) -> array.Element_Type {
    result := array.*[array.count-1];
    array.count -= 1;
    return result;
}

xar_find :: (using array: Xar, item: array.Element_Type) -> s64 {
    for array if it == item then return it_index;
    return -1;
}

quick_sort :: quick_sort_iter;

// Copy of Random.quick_sort for array views, adapter for Xar. Pretty slow because it keeps re-computing the chunk and details from scratch instead of just incrementing them.
// I kept this just for reference. You should probably use quick_sort/quick_sort_iter.
// -rluba, 2025-07-16
quick_sort_simple :: (array: $T/Xar, f: (array.Element_Type, array.Element_Type) -> $R) {
    quicksort_helper :: (a: T, start: s64, n: s64, f: (array.Element_Type, array.Element_Type) -> R) {
        if n < 2 return;

        p := a[start + n / 2];

        i := 0;
        j := n-1;

        while true {
            ai := *a[start + i];
            while f(ai.*, p) < 0  {
                i += 1;
                ai = *a[start + i];
            }
            aj := *a[start + j];
            while f(p, aj.*) < 0  {
                j -= 1;
                aj = *a[start + j];
            }

            if i >= j break;

            t := ai.*;
            ai.* = aj.*;
            aj.* = t;

            i += 1;
            j -= 1;
        }

        quicksort_helper(a, start, i, f);
        quicksort_helper(a, start + i, n - i, f);
    }

    quicksort_helper(array, 0, array.count, f);
}

// Variant of quick_sort_simple that uses iterators to avoid having to re-compute the chunk etc. on every access. -rluba, 2025-07-18
quick_sort_iter :: (array: $T/Xar, f: (array.Element_Type, array.Element_Type) -> $R) {
    quicksort_helper :: (a: *T, start: s64, n: s64, f: (array.Element_Type, array.Element_Type) -> R) {
        if n < 2 return;

        p := a.*[start + n / 2];

        ai_iter := xar_iterator(a, start + 0);
        aj_iter := xar_iterator(a, start + n-1);

        ai := xar_get(a, ai_iter);
        assert(ai != null);
        aj := xar_get(a, aj_iter);
        assert(aj != null);
        while true {
            while f(ai.*, p) < 0  {
                ai = xar_next(a, *ai_iter);
                assert(ai != null);
            }
            while f(p, aj.*) < 0  {
                aj = xar_prev(a, *aj_iter);
                assert(aj != null);
            }

            if ai_iter.it_index >= aj_iter.it_index break;

            t := ai.*;
            ai.* = aj.*;
            aj.* = t;

            ai = xar_next(a, *ai_iter);
            assert(ai != null);
            aj = xar_prev(a, *aj_iter);
            assert(aj != null);
        }

        quicksort_helper(a, start, ai_iter.it_index - start, f);
        quicksort_helper(a, ai_iter.it_index, n - (ai_iter.it_index - start), f);
    }

    quicksort_helper(*array, 0, array.count, f);
}


#scope_module

xar_get_chunk_and_index :: (using array: $T/Xar, index: int) -> chunk_index: int, index_in_chunk: int, chunk_cap: int {
    index_in_chunk := index;
    chunk_cap := 1 << first_chunk_size_shift;
    chunk_index: u8 = 0;

    i_shift := index >> first_chunk_size_shift; // accounts for the size of first chunk (which all other chunks are sized on)
    if i_shift > 0 {
        chunk_index = cast(u8) (bit_scan_reverse(i_shift) - 1);
        chunk_cap      = 1 << (chunk_index + first_chunk_size_shift);
        assert(chunk_cap == (1 << (bit_scan_reverse(index) - 1)));
        index_in_chunk -= chunk_cap;
        assert(index_in_chunk == ((index) & ~chunk_cap));// NOTE: same number in this as total that came before
        chunk_index    += 1;
        assert(chunk_index < max_chunks, "Chunk out of bounds: % of %", chunk_index, max_chunks); // account for initial chunk
    }

    return chunk_index, index_in_chunk, chunk_cap;
} @NoProfile

xar_get_number_of_chunks_for_count :: (using array: *$T/Xar, count: int) -> int {
    // NOTE: close to a log_ceil_b2
    last_i_shift := (count - 1) >> first_chunk_size_shift;
    last_chunk_i: u8 = (bit_scan_reverse(last_i_shift | 1) - 1) + (last_i_shift > 0); // + first chunk
    number_of_chunks: u8 = (count > 0) * (last_chunk_i + 1); // i => c
    assert(number_of_chunks <= max_chunks);
    return number_of_chunks;
} @NoProfile

#import "Basic";
#import "Bit_Operations";
