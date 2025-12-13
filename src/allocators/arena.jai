DEFAULT_VIRTUAL_MEMORY_RESERVE : s64 : 256 * 1024 * 1024;
MIN_VIRTUAL_MEMORY_RESERVE : s64 : 32 * 1024 * 1024;
COMMIT_SIZE : s64 : 2 * 1024 * 1024;
DEFAULT_ALIGNMENT : s64 : 16;

LOW_LEVEL_MEMORY_TRACKING :: false;

#assert(COMMIT_SIZE >= size_of(Arena));

#scope_export

Arena :: struct {
    debug_name: string;

    curr: *Arena;
    prev: *Arena;

    base:  s64;
    pos:   s64;
    com:   s64;
    cap:   s64;
    flags: ArenaFlags;

    high_water_mark: s64;

    #if LOW_LEVEL_MEMORY_TRACKING {
        tracking_id: *u8;
        pause_tracking: bool;
    }
}

ArenaTemp :: struct {
    arena: *Arena;
    pos: s64;
}

ArenaFlags :: enum_flags {
    NONE                :: 0x0;
    DO_NOT_GROW         :: 0x1;
    DOES_NOT_OWN_MEMORY :: 0x2;
}

get_null_arena :: () -> *Arena {
    return *fallback_arena;
}

create_arena_from_preallocated_memory :: (mem: *void, cap: s64) -> *Arena {
    if cap < size_of(Arena) then return *fallback_arena;

    arena := bootstrap_arena_from_memory(mem, cap, 0, .NONE);
    return arena;
}

make_arena :: (debug_name: string = "", cap: s64 = DEFAULT_VIRTUAL_MEMORY_RESERVE, fixed: bool = false) -> *Arena {
    arena := bootstrap_arena(null, cap, fixed);
    arena.debug_name = debug_name;

    #if LOW_LEVEL_MEMORY_TRACKING {
        if debug_name {
            arena.tracking_id = to_c_string(arena.debug_name,, global_allocator);
        }
    }
    return ifx arena then arena else *fallback_arena;
}

free_arena :: (arena: *Arena) {
    #if LOW_LEVEL_MEMORY_TRACKING {
        if arena.tracking_id {
            ___tracy_emit_memory_discard(arena.tracking_id, 0);
        }
    }

    prev : *Arena = null;
    curr := arena.curr;

    while curr {
        prev = curr.prev;
        if curr != *fallback_arena && !(curr.flags & .DOES_NOT_OWN_MEMORY) {
            free_virtual_memory(curr, curr.cap);
        }
        curr = prev;
    }
}

reset :: (arena: *Arena) {
    #if LOW_LEVEL_MEMORY_TRACKING {
        if arena.tracking_id {
            ___tracy_emit_memory_discard(arena.tracking_id, 0);
        }
    }
    pop_to(arena, 0);
}

top :: (arena: *Arena) -> s64 {
    curr := arena.curr;
    pos := curr.base + curr.pos;
    return pos;
}

get_high_water_mark :: (arena: *Arena) -> s64 {
    return arena.high_water_mark;
}

pop_to :: (arena: *Arena, pos: s64) {
    arena.high_water_mark = max(arena.high_water_mark, arena.curr.base + arena.curr.pos);
    pos                   = max(pos, size_of(Arena));

    current := arena.curr;
    prev: *Arena = null;

    while current.base >= pos {
        prev = current.prev;
        free_virtual_memory(current, current.cap);
        current = prev;
    }

    current.pos = pos - current.base;
    arena.curr = current;
}

pop :: (arena: *Arena, size: s64) {
    pos := top(arena);
    if pos >= size {
        pop_to(arena, pos - size);
    }
}

push_size :: (arena: *Arena, size: s64, $alignment : s64 = DEFAULT_ALIGNMENT, $initialized := true) -> *void {
    #assert(alignment > 0);

    current := arena.curr;
    mem     := current.(*u8) + current.pos;
    aligned := align_up(mem, alignment);
    pos     := current.pos + (aligned - mem) + size;

    if pos > current.cap {
        if arena.flags & .DO_NOT_GROW {
            return null;
        }

        current = bootstrap_arena(arena.curr, max(size + size_of(Arena), arena.cap * 2), false);

        if !current then return null;

        arena.curr  = current;

        mem         = current.(*u8) + current.pos;
        aligned     = align_up(mem, alignment);
        pos         = current.pos + (aligned - mem) + size;
    }

    if pos > current.com {
        commit := align_up(pos, COMMIT_SIZE) - current.com;
        if !commit_virtual_memory(current.(*u8) + current.com, commit) {
            return null;
        }
        current.com += commit;
    }

    current.pos = pos;

    #if initialized {
        memset(aligned, 0, size);
    }

    return aligned;
} @NoProfile

push :: (arena: *Arena, $T: Type, $alignment: s64 = DEFAULT_ALIGNMENT, $initialized := true) -> *T {
    mem := push_size(arena, size_of(T), alignment = alignment, initialized = false);

    #if initialized {
        ini :: initializer_of(T);
        #if ini  inline ini(mem);
        else     memset(mem, 0, size_of(T));
    }

    return mem.(*T);
} @NoProfile

push_array :: (arena: *Arena, count: s64, $T: Type, $alignment : s64 = DEFAULT_ALIGNMENT, $initialized := true) -> []T {
    if !count return .[];

    mem := push_size(arena, xx (count * size_of(T)), alignment = alignment, initialized = false);

    #if initialized {
        ini :: initializer_of(T);
        #if ini {
            for 0..count-1 {
                inline ini(mem);
                mem += size_of(T);
            }
        } else {
            memset(mem, 0, count * size_of(T));
        }
    }

    result: [] T = ---;
    result.count = count;
    result.data  = mem;

    return result;
} @NoProfile

owns :: (arena: *Arena, mem: *void) -> bool {
    curr := arena.curr;
    while curr {
        if mem >= curr && mem < (curr + curr.cap) {
            return true;
        }
        curr = curr.prev;
    }
    return false;
}

begin_temp_alloc :: (arena: *Arena) -> ArenaTemp {
    pos := top(arena);
    #if LOW_LEVEL_MEMORY_TRACKING {
        arena.pause_tracking = true;
    }
    return .{ arena, pos };
} @NoProfile

end_temp_alloc :: (temp: ArenaTemp) {
    pop_to(temp.arena, temp.pos);
    #if LOW_LEVEL_MEMORY_TRACKING {
        temp.arena.pause_tracking = false;
    }
} @NoProfile

scoped_temp_alloc :: (arena: *Arena) #expand {
    __mark := begin_temp_alloc(arena);
    `defer end_temp_alloc(__mark);
} @NoProfile

push_scoped_temp_alloc :: (arena: *Arena) #expand {
    __mark        := begin_temp_alloc(arena);
    old_allocator := context.allocator;

    context.allocator.proc = arena_allocator_proc;
    context.allocator.data = arena;

    `defer context.allocator = old_allocator;
    `defer end_temp_alloc(__mark);
}

push_arena :: (arena: *Arena) #expand #no_debug {
    old_allocator     := context.allocator;

    context.allocator.proc = arena_allocator_proc;
    context.allocator.data = arena;

    `defer context.allocator = old_allocator;
}


#scope_file

bootstrap_arena_from_memory :: (mem: *void, cap: s64, com: s64, flags: ArenaFlags) -> *Arena {
    arena := mem.(*Arena);
    arena.base  = 0;
    arena.pos   = size_of(Arena);
    arena.com   = com;
    arena.cap   = cap;
    arena.prev  = null;
    arena.curr  = arena;
    arena.flags = flags;
    arena.high_water_mark = 0;
    return arena;
}

bootstrap_arena :: (prev: *Arena, cap: s64, is_fixed: bool) -> *Arena {
    cap = max(MIN_VIRTUAL_MEMORY_RESERVE, cap);

    mem := alloc_virtual_memory(cap, false);
    if !mem then return null;

    if !commit_virtual_memory(mem, COMMIT_SIZE) {
        free_virtual_memory(mem, cap);
        return null;
    }

    flags := ArenaFlags.NONE;

    if is_fixed {
        flags |= .DO_NOT_GROW;
    }

    arena := bootstrap_arena_from_memory(mem, cap, COMMIT_SIZE, flags);

    if prev {
        arena.prev = prev;
        arena.base = prev.base + prev.cap;
    }

    return arena;
}

fallback_arena : Arena;

#scope_export

arena_allocator_proc :: (mode: Allocator_Mode, requested_size: s64, old_size: s64, old_memory: *void, allocator_data: *void) -> *void {
    if #complete mode == {
        case .FREE;   return null;
        case .RESIZE; #through;
        case .ALLOCATE;
            arena := cast(*Arena) allocator_data;
            Basic.assert(arena != null);

            result := push_size(arena, requested_size);
            if mode == .RESIZE {
                size_to_copy := ifx old_size < requested_size then old_size else requested_size;
                if result && size_to_copy then memcpy(result, old_memory, size_to_copy);
            }

            #if LOW_LEVEL_MEMORY_TRACKING {
                if arena.tracking_id && !arena.pause_tracking {
                    ___tracy_emit_memory_alloc_named(result, xx requested_size, 0, arena.tracking_id);
                }
            }
            return result;

        case .STARTUP;      #through;
        case .SHUTDOWN;
            return null;

        case .THREAD_START; #through;
        case .THREAD_STOP;
            Basic.assert(false, "Multithreaded access is not supported by arena_allocator_proc.\n");
            return null;

        case .CREATE_HEAP; #through;
        case .DESTROY_HEAP;
            Basic.assert(false, "Create/Destroy heap are not supported by arena_allocator_proc\n");
            return null;

        case .IS_THIS_YOURS;
            arena := cast(*Arena) allocator_data;
            return cast(*void) (ifx owns(arena, old_memory) then 1 else 0);

        case .CAPS;
            if old_memory { (cast(*string)old_memory).* = CAPS_VERSION_STRING; }
            return cast(*void) (Allocator_Caps.HINT_I_AM_A_FAST_BUMP_ALLOCATOR | .IS_THIS_YOURS);
    }
} @NoProfile

#scope_file;

Basic  :: #import "Basic";
System :: #import "System";

max :: inline (a: $T, b: T) -> T
{
    return ifx a > b then a else b;
}

align_up :: (x: $T, p: s64) -> T
{
    return (((x) + (p)-1) & ~((p)-1));
}

align_up :: (xmem: *u8, alignment: s64) -> *u8
{
    x := xmem.(s64);
    aligned := align_up(x, alignment);
    return aligned.(*u8);
}

#if OS == .WINDOWS {
    Windows :: #import "Windows";
    PAGE_SIZE :: 4096;

    alloc_virtual_memory :: (size: s64, commit: bool) -> *void {
        flags : Windows.DWORD = Windows.MEM_RESERVE;
        if commit then flags |= Windows.MEM_COMMIT;
        return Windows.VirtualAlloc(null, cast(u64) size, flags, Windows.PAGE_READWRITE);
    }

    commit_virtual_memory :: (ptr: *void, size: s64) -> bool {
        return Windows.VirtualAlloc(ptr, cast(u64) size, Windows.MEM_COMMIT, Windows.PAGE_READWRITE) != null;
    }

    decommit_virtual_memory :: (ptr: *void, size: s64) {
        Windows.VirtualFree(ptr, cast(u64) size, Windows.MEM_DECOMMIT);
    }

    free_virtual_memory :: (ptr: *void, size: s64) {
        Windows.VirtualFree(ptr, 0, Windows.MEM_RELEASE);
    }
} else #if OS == .LINUX {
    #import "POSIX";
    PAGE_SIZE :: 4096;

    alloc_virtual_memory :: (size: s64, commit: bool) -> *void {
        prot: s32 = cast(s32) ifx commit then (PROT_READ | PROT_WRITE) else PROT_NONE;

        ptr := mmap(null, cast(u64) size, prot,
                    MAP_PRIVATE | MAP_ANON,
                    -1, 0);

        if ptr == cast(*void) -1 {
            return null;
        }

        return ptr;
    }


    // Commit existing reserved memory
    commit_virtual_memory :: (ptr: *void, size: s64) -> bool {
        result := mprotect(ptr, cast(u64) size, PROT_READ | PROT_WRITE);
        return result == 0;
    }


    // Decommit a region (turn into inaccessible)
    decommit_virtual_memory :: (ptr: *void, size: s64) {
        mprotect(ptr, cast(u64) size, PROT_NONE);
    }


    // Free the entire allocated region
    free_virtual_memory :: (ptr: *void, size: s64) {
        munmap(ptr, cast(u64) size);
    }
}

CAPS_VERSION_STRING :: "Arena";
