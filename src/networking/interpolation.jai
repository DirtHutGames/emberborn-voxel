apply_visual_interpolation :: (world: *World, states: [] *State_Snapshot, alpha: float) {

    assert(states.count >= 2);

    // depending on what alpha value, pick the two states to interp between:
    // eg: given 4 snapshots:
    // 0 --- 0.25 --- 0.5 --- 1
    // [ 0-1 ]  [ 1-2 ] [ 2-3 ]

    range := 1. / cast(float) (states.count - 1);

    segment_index := alpha * (states.count - 1);
    a_index: s64 = clamp(cast(s64) floor(segment_index), 0, states.count - 2);
    b_index: s64 = a_index + 1;
    new_alpha: float = frac(segment_index - a_index);

    state_a := states[a_index];
    state_b := states[b_index];

    log_verbose("applying visual interpolation  % -> % (alpha: % - initial %)", state_a.tick, state_b.tick, new_alpha, alpha);

    for entity : state_b.entities.all {
        found_active, active := get(world, -entity.entity_id);
        found_previous, previous := get(*state_a.entities, entity.entity_id);
        found_next, next := get(*state_b.entities, entity.entity_id);
        if found_active && found_previous && found_next {
            interpolate_entity(active, previous, next, new_alpha);
        }
    }
}

interpolate_entity :: (active: *$Entity_Type/Entity, previous: *Entity_Type, next: *Entity_Type, alpha: float) {
    #insert -> string {
        recurse_members :: (sb: *String_Builder, member: Type_Info_Struct_Member, prefix: string) {
            if has_note(member, "VisualInterp") {
                sbprint(sb, "active%1.%2 = lerp(previous%1.%2, next%1.%2, alpha);\n", prefix, member.name);
            }
            if member.type.type == .STRUCT {
                for sub_member : member.type.(*Type_Info_Struct).members {
                    recurse_members(sb, sub_member, tprint("%.%", prefix, member.name));
                }
            }
        }

        sb: String_Builder;

        for member : Entity_Type.(*Type_Info_Struct).members {
            recurse_members(*sb, member, "");
        }

        return builder_to_string(*sb);
    }
}

interpolate_entity :: (active: Dynamic_Entity_Handle, previous: Dynamic_Entity_Handle, next: Dynamic_Entity_Handle, alpha: float) {
    assert(active.type == previous.type && active.type == next.type, "Entity type mismatch %, %, %", active.type, previous.type, next.type);

    INSERT_STRING :: #string DONE
    interpolate_entity(cast(*%1) active.entity, cast(*%1) previous.entity, cast(*%1) next.entity, alpha);
    DONE

    #insert #run generate_switch_on_entity_type("active.type", INSERT_STRING);
}

#scope_file

