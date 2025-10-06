State_Snapshot :: struct {
    entities: Entity_Manager;

    tick: Tick;
    timestamp: float64;
}

create_snapshot :: (world: *World) -> State_Snapshot {
    result: State_Snapshot;
    result.tick = g_time.current_fixed_tick;
    result.timestamp = seconds_since_init();

    for entity : world.all {
        if test_flag_bit(entity.replication.flags, .REPLICATE_TO_CLIENT) {
            snapshot_entity := spawn_entity_dynamic(*result.entities, entity.type, entity.entity_id);
            copy_entity(snapshot_entity.entity, entity.entity, entity.type, .["NoSync"],, arena_allocator(result.entities.arena));
        }
    }

    return result;
}

free_snapshot :: (snapshot: *State_Snapshot) {
    free_manager(*snapshot.entities);
}

apply_snapshot_for_type :: (world: *World, array: *Entity_Array) {
    for e : array {
        // transform the entity ids assigned to entities provided by the server have a different id space than the client.
        local_id := -e.id;

        found, handle := get(world, local_id);

        // entity is not yet known, therefore must be spawned on the client
        if !found {
            new_entity := spawn_entity(world, array.type, id = local_id);
            new_entity.replication.flags |= .REPLICATED;
            handle = make_dynamic(new_entity);
        }
        success, entity := resolve(*handle);
        assert(success);

        assert(test_flag_bit(entity.replication.flags, .REPLICATED));
        copy_entity(cast(*array.type) entity, e, no_copy_notes = .["NoSync"],, arena_allocator(world.arena));
        // hack: fixup the entity id which was copied in `copy_entity`:
        entity.id = local_id;
    }
}

apply_snapshot :: (world: *World, snapshot: *State_Snapshot) {
    PER_ENTITY_TYPE_STRING :: #string DONE
        apply_snapshot_for_type(world, *snapshot.entities.by_type._%1);
    DONE

    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            sbprint(*sb, PER_ENTITY_TYPE_STRING, it);
        }
        return builder_to_string(*sb);
    }
}

// Serialize the packet into a set of regular buffers from our bucket arrays
to_packet :: (snapshot: *State_Snapshot) -> State_Packet {
    result: State_Packet;
    result.tick = snapshot.tick;
    result.timestamp = snapshot.timestamp;

    PER_ENTITY_TYPE_STRING :: #string DONE
        for e : snapshot.entities.by_type._%1 {
            array_add(*result._%1, e);
        }
    DONE

    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            sbprint(*sb, PER_ENTITY_TYPE_STRING, it);
        }
        return builder_to_string(*sb);
    }
    return result;
}

from_packet :: (packet: State_Packet) -> State_Snapshot {
    result: State_Snapshot;
    result.tick = packet.tick;
    result.timestamp = packet.timestamp;
    PER_ENTITY_TYPE_STRING :: #string DONE
        for * e : packet._%1 {
            handle := spawn_entity(*result.entities, %1, id = e.id);
            copy_entity(handle.entity, e, no_copy_notes = .["NoSync"],, arena_allocator(result.entities.arena));
        }
    DONE

    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            sbprint(*sb, PER_ENTITY_TYPE_STRING, it);
        }
        return builder_to_string(*sb);
    }
    return result;
}
