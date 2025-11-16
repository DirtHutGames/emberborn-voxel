#scope_export

NULL_HANDLE :: 0;

HandleManager :: struct {
    free_handles: Xar(u32);
    transient_handles: Xar(u32);
    next_free_handle: u32 = 1; // start at 1, 0 indicates null
    max_handle: u32 = U32_MAX;
    arena: *Arena;
}

is_valid_handle :: (using manager: *HandleManager, handle: u32) -> bool {
    // additional checks in debug builds
    #if ENABLE_ENSURE {
        // not yet allocated:
        if handle >= next_free_handle {
            return false;
        }

        if xar_find(free_handles, handle) {
            return false;
        }
    }
    return handle != 0;
}

alloc_handle :: (using manager: *HandleManager, transient: bool = false) -> u32 {
    if !arena {
        arena = make_arena();
        free_handles.allocator = arena_allocator(arena);
        transient_handles.allocator = arena_allocator(arena);
    }
    result: u32 = 0;
    if free_handles.count > 0 {
        result = pop(*free_handles);
    } else if next_free_handle <= max_handle {
        result = next_free_handle;
        next_free_handle += 1;
    }

    if transient && result > 0 {
        xar_add(*transient_handles, result);
    }

    return result;
}

free_handle :: (using manager: *HandleManager, handle: u32) {
    if handle != 0 {
        xar_add(*free_handles, handle);
    }
}

free_transient_handles :: (using manager: *HandleManager) {
    if transient_handles.count > 0 {
        xar_append(*free_handles, transient_handles);
        xar_reset_keeping_memory(*transient_handles);
    }
}
