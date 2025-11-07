each_entity_with :: (entities: *Entity_Manager, $types: ..Type) -> Fragment_Iter(types) {
    return .{ entities = entities };
}

for_expansion :: (iter: Fragment_Iter, body: Code, flags: For_Flags) #expand {
    `it_index := 0;
    `it: Entity_View(iter.types) = ---;

    // this is really dumb, but unfortunately this is currently the simplest way to ensure the debugger is usable
    views: [..] Entity_View(iter.types);
    array_arena(*views, frame_arena());

    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            has_all, names := entity_type_has_all(it, iter.types);
            if has_all {
                sbprint(*sb, "for entity, _index : iter.entities.by_type._% {\n", it);
                sbprint(*sb, "view := array_add(*views);\n");
                sbprint(*sb, "view._entity = entity;\n");
                for 0..iter.types.count-1 {
                    sbprint(*sb, "view._% = *entity.%;\n", iter.types[it], names[it]);
                }
                sbprint(*sb, "}\n", it);
            }
        }
        return builder_to_string(*sb);
    }

    for view : views {
        `it = view;
        #insert body;
        `it_index += 1;
    }
}

Fragment_Iter :: struct(types: [] Type) {
    entities: *Entity_Manager;
}

Entity_View :: struct(types: [] Type) {
    // Debug entity pointer. Useful to be able to inspect the full state of the current entity.
    _entity: *Entity;

    #insert -> string {
        sb: String_Builder;
        for type : types {
            sbprint(*sb, "_%1: *%1;\n", type);
        }
        return builder_to_string(*sb);
    }
}

#scope_file

entity_type_has_all :: (entity_type: Type, types: [] Type) -> bool, [] string {
    entity_ti := cast (*Type_Info_Struct) entity_type;
    assert(entity_ti.type == .STRUCT);

    results: [..] string;
    if #compile_time {
        results.allocator = temp;
    } else {
        array_arena(*results, frame_arena());
    }

    for type : types {
        has_type := false;

        for entity_ti.members {
            found, name := member_has_type(it, cast (*Type_Info) type);
            if found {
                has_type = true;
                array_add(*results, name);
                break;
            }
        }

        if !has_type then return false, .[];
    }

    return true, results;
}

member_has_type :: (ti: Type_Info_Struct_Member, target: *Type_Info) -> bool, string {
    if ti.type == target {
        return true, ti.name;
    }

    if test_flag_bit(ti.flags, .AS) {
        // if the member is #as, then it must be a struct and is safe to cast to struct
        for member : ti.type.(*Type_Info_Struct).members {
            found, name := member_has_type(member, target);
            if found {
                return found, name;
            }
        }
    }
    return false, "";
}
