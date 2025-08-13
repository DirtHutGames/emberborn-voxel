each_entity_with :: (entities: *Entity_Manager, $types: ..Type) -> Entity_Iter(types) {
    return .{ entities = entities };
}

for_expansion :: (iter: Entity_Iter, body: Code, flags: For_Flags) #expand {
    // inject the local variables for each of the iterator types:
    #insert -> string {
        types := iter.types;
        b: String_Builder;
        for types {
            sbprint(*b, "`_%1: *%2 = null;\n", to_lower_copy(tprint("%", it)), it);
        }
        return builder_to_string(*b);
    }

    index := 0;
    `it: *Entity = null;
    `it_index := 0;

    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            has_all, names := entity_type_has_all(it, iter.types);
            if has_all {
                sbprint(*sb, "for entity, _index : iter.entities.by_type._% {\n", it);
                sbprint(*sb, "it = cast(*Entity) entity;\n", it);
                for 0..iter.types.count-1 {
                    sbprint(*sb, "_% = *entity.%;\n", to_lower_copy(tprint("%", iter.types[it])), names[it]);
                }
                sbprint(*sb, "#insert body;\n", it);
                sbprint(*sb, "it_index += 1; \n", it);
                sbprint(*sb, "}\n", it);
            }
        }
        return builder_to_string(*sb);
    }
}

Entity_Iter :: struct(types: [] Type) {
    entities: *Entity_Manager;
}

#scope_file

entity_type_has_all :: (entity_type: Type, types: [] Type) -> bool, [] string {
    entity_ti := cast (*Type_Info_Struct) entity_type;
    assert(entity_ti.type == .STRUCT);

    results: [..] string;
    results.allocator = temp;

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
