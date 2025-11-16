// #todo: per-thread
scratch_arena: *Arena;

// temporary arena until refactor is complete. Will be removed.
global_arena: *Arena;
// Arena for all persistent allocations which should last the entire duration of the program.
persistent_arena: *Arena;

global_allocator: Allocator;

init_allocators :: () #expand {
    // push a new custom global heap
    // #TODO: this is temporary until everything can be moved into arenas.
    //  Code which has not yet been migrated will be allocated from this `global_allocator` heap and can be easily grepped
    //  and replaced incrementally.
    global_allocator = create_heap(context.allocator);

    // Global arena is a temporary arena which can be used when migrating code
    // to support arenas but the proper lifetime handling of that arena is not yet ready.
    global_arena = make_arena("(Unmarked)");
    persistent_arena = make_arena("Persistent");

    // we have a rotating buffer of per-frame arenas which allow us to group all allocations which
    // have the lifetime of a single render frame. The cycling buffers allows us to reference memory from
    // the previous frame which can sometimes be useful.
    // #TODO: [roey] I'm not yet sure if we will keep the concept of a rotating per-frame arena but
    //  it seems better to assume that we will first and design the code around it as fitting it in
    //  later is much more challenging than removing it.
    for 0..frame_arenas.count-1 {
        frame_arenas[it] = make_arena("Frame");
    }

    // Scratch arena is where temporary unknown-sized allocations can be made (usually preceeded by a `push_scoped_temp_alloc`).
    // This is memory which can be reset at any point during program execution and should only be used for things like
    // constructing temporary strings, scratch arrays, etc.
    scratch_arena = make_arena("Scratch");

    // Push an allocator which asserts if it is ever called to prevent unknowingly allocating from an unknown heap.
    // We prefer to be 100% explicit about what code is allocating and where it is allocating from. This can be toggled
    // off for non-debug builds so we don't accidentally assert at runtime but is very useful for guaranteeing memory
    // is not unexpectedly being allocated from elsehere.
    context.allocator = .{assert_allocator_proc, null};
}

arena_allocator :: inline (arena: *Arena) -> Allocator {
    return .{ arena_allocator_proc, arena };
}

assert_allocator_proc :: (mode: Allocator_Mode, requested_size: s64, old_size: s64, old_memory: *void, allocator_data: *void) -> *void {
    if mode == .ALLOCATE {
        assert(false, "Default allocation detected! Ensure that an allocator is explicitly passed to any function which might allocator memory.");
    }
    if old_memory != null && mode == .FREE {
        assert(false, "Default allocation detected! Ensure that an allocator is explicitly passed to any function which might allocator memory.");
    }
    return null;
}

frame_arena :: inline () -> *Arena {
    return frame_arenas[g_time.current_tick % 2];
}

frame_allocator :: inline () -> Allocator {
    return arena_allocator(frame_arena());
}

reset_frame_arena :: inline () {
    reset(frame_arena());
}

// Utility functions:

array_arena :: inline (arr: *[..] $T, arena: *Arena) {
    arr.allocator = arena_allocator(arena);
}

reset_arena :: inline (arr: *[..] $T, arena: *Arena) {
    inline array_forget(arr);
    arr.allocator = arena_allocator(arena);
}


reset_arena :: inline (using array: *Xar, arena: *Arena) {
    xar_reset(array);
    array.allocator = arena_allocator(arena);
}

#scope_file

frame_arenas: [2] *Arena;
