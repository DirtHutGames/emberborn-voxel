Brick_Slot_Allocator :: struct {
    max_bounds: Vector2u;
    sectors: [..] Sector_Alloc_Info;

    free_list: Sector_Free_List;
}

init :: (using allocator: *Brick_Slot_Allocator, in_max_bounds: Vector2u, arena: *Arena) {
    sectors.allocator = arena_allocator(arena);
    max_bounds = in_max_bounds;
    array_resize(*sectors, max_bounds.x * max_bounds.x * max_bounds.y);

    init(*free_list, U32_MAX / Sector_Alloc_Info.PAGE_SIZE, arena);
}

reserve :: (using allocator: *Brick_Slot_Allocator, sector: *Sector_Alloc_Info, new_mask: u64, new_lod: u32) {
    curr_size := get_num_pages(sector.alloc_mask, get_level_of_detail(sector));
    new_size := get_num_pages(new_mask, new_lod);
    set_base_page(sector, realloc(*free_list, get_base_page(sector), curr_size, new_size));

    if get_base_page(sector) == 0 && new_size > 0 {
        assert(false); // unable to allocate page for new sector!
    }

    sector.alloc_mask = new_mask;
    set_level_of_detail(sector, new_lod);
}

get_sector :: (using allocator: *Brick_Slot_Allocator, pos: Vector3u) -> *Sector_Alloc_Info {
    if ((pos.x | pos.z) >= max_bounds.x || pos.y >= max_bounds.y) {
        return null;
    }
    index := get_linear_index(pos, max_bounds.x, max_bounds.y);
    return *sectors[index];
}

get_sector :: (using allocator: *Brick_Slot_Allocator, pos: Vector3i) -> *Sector_Alloc_Info {
    return get_sector(allocator, cast,force(Vector3u) pos);
}

Sector_Free_List :: struct {
    Range :: struct {
        start: u32;
        count: u32;
    }

    free_ranges: [..] Range;

    num_allocated: u32;
    capacity: u32;
}

compare :: (a: Sector_Free_List.Range, b: Sector_Free_List.Range) -> bool {
    return a.start == b.start && a.count == b.count;
}

init :: (using free_list: *Sector_Free_List, cap: u32, arena: *Arena) {
    free_ranges.allocator = arena_allocator(arena);
    array_add(*free_ranges, .{1, cap});
    capacity = cap;
}

realloc :: (using free_list: *Sector_Free_List, base_addr: u32, curr_size: u32, new_size: u32) -> u32 {
    if new_size <= curr_size {
        if new_size != curr_size {
            free(free_list, base_addr + new_size, curr_size - new_size);
        }
        return ifx new_size == 0 then 0 else base_addr;
    }
    ensure(ifx base_addr == 0 then curr_size == 0 else true);
    ensure(new_size >= curr_size);

    if base_addr != 0 {
        index: s64 = -1;
        {
            for free_ranges {
                if it.start > base_addr {
                    index = it_index;
                    break;
                }
            }
        }
        curr_end_addr := base_addr + curr_size;
        new_end_addr := base_addr + new_size;

        if index != -1 && free_ranges[index].start == curr_end_addr && new_end_addr < (free_ranges[index].start + free_ranges[index].count) {
            split(free_list, free_ranges[index], new_end_addr - free_ranges[index].start);
            return base_addr;
        }

        free(free_list, base_addr, curr_size);
    }

    best_node := -1;
    for free_ranges {
        if it.count >= new_size && ((best_node == -1) || it.count < free_ranges[best_node].count) {
            best_node = it_index;
        }
    }

    if best_node != -1 {
        free_addr_base := free_ranges[best_node].start;
        split(free_list, free_ranges[best_node], new_size);
        return free_addr_base;
    }
    return 0;
}

split :: (using free_list: *Sector_Free_List, range: Sector_Free_List.Range, count: u32) {
    if range.count > count {
        array_add(*free_ranges, .{range.start + count, range.count - count});
        // #TODO: this is hella stupid
        quick_sort(free_ranges, x => x.start);
    }
    {
        found, index := array_find(free_ranges, range, compare);
        if ensure(found) array_ordered_remove_by_index(*free_ranges, index);
    }
    num_allocated += count;
}

free :: (using free_list: *Sector_Free_List, base_addr: u32, size: u32) {
    ensure(size > 0);
    num_allocated -= size;

    array_add(*free_ranges, .{base_addr, size});
    quick_sort(free_ranges, x => x.start);

    found, index := array_find(free_ranges, .{base_addr, size}, compare);
    if !ensure(found) then return;

    if index != free_ranges.count - 1 {
        index += 1;
    }

    // collapse from right to left:
    while index > 0 {
        next := index;
        index -= 1;

        if free_ranges[index].start + free_ranges[index].count == free_ranges[next].start {
            free_ranges[index].count += free_ranges[next].count;
            array_ordered_remove_by_index(*free_ranges, next);
        } else if free_ranges[index].start < base_addr {
            break;
        }
    }
}

#scope_file

get_num_pages :: (mask: u64, lod: u32) -> u32 {
    size := popcount(mask).(u32) * get_brick_stride(lod);

    m : u32 : Sector_Alloc_Info.PAGE_SIZE;
    return (size + m - cast(u32) 1) / m;
}
