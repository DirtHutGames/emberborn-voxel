Entity_ID :: #type,distinct u32;

Entity :: struct {
    type:       Type;
    manager:    *Entity_Manager;
    locator:    Bucket_Locator;
    id:         Entity_ID;

    // properties shared by all entities
    position:   Position;
    name:       Name;
}

as_base_entity :: () -> Code #compile_time {
    result := #code #if 1 { 
        #as using entity: Entity;
        entity.type = #this;
    };
    return result;
}

Entity_Manager :: struct {
    all:        [..] *Entity;
    by_type:    Entity_Storage;
    next_id:    Entity_ID;
}

Entity_Storage :: struct {
    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            print_to_builder(*sb, "_%1: Bucket_Array(%1, ENTITIES_PER_BUCKET, true);\n", it);
        }
        return builder_to_string(*sb);
    }
}

Entity_Handle :: struct($Entity_Type: Type) {
    manager:    *Entity_Manager;
    // cached pointer to the entity. This needs to be resolved before the handle can be used.
    entity:     *Entity_Type;
    // where to find the entity in its type's storage.
    locator:    Bucket_Locator;
    // id of the entity when the handle was created:
    id:         Entity_ID;
}

Dynamic_Entity_Handle :: struct {
    type:       Type;
    manager:    *Entity_Manager;
    // cached pointer to the entity. This needs to be resolved before the handle can be used.
    entity:     *Entity;
    // where to find the entity in its type's storage.
    locator:    Bucket_Locator;
    // id of the entity when the handle was created:
    id:         Entity_ID;
}

//------------------------------ Spawning Entities ------------------------------ 

spawn_entity :: (using entity_manager: *Entity_Manager, $entity_type: Type) -> *entity_type {
    assert(entity_type.(*Type_Info).type == .STRUCT);

    bucket := bucket_for_entity_type(entity_manager, entity_type);

    locator, ptr := bucket_array_add(bucket, .{});

    ptr.manager = entity_manager;
    ptr.locator = locator;
    ptr.id = next_id;

    array_add(*all, ptr);

    next_id += 1;

    return ptr;
}

spawn_entity_dynamic :: (using entity_manager: *Entity_Manager, entity_type: Type) -> *Entity {
    #insert -> string {
        PER_ENTITY_TYPE_STRING :: #string DONE
            case %1;
                return spawn_entity(entity_manager, %1);
        DONE

        sb: String_Builder;
        sbprint(*sb, "if entity_type == {\n");
        for type : ENTITY_TYPES {
            sbprint(*sb, PER_ENTITY_TYPE_STRING, type.(*Type_Info_Struct).name);
        }
        sbprint(*sb, "}\n");
        return builder_to_string(*sb);
    }
    return null;
}

//------------------------------ Destroying Entities ------------------------------ 

destroy_entity :: (using entity_manager: *Entity_Manager, entity: *$Entity_Type/Entity) {
    bucket := bucket_for_entity_type(entity_manager, Entity_Type);

    bucket_array_remove(bucket, entity.locator);
    array_unordered_remove_by_value(*all, entity);
}

destroy_entity_dynamic :: (using entity_manager: *Entity_Manager, entity: *Entity) {
    #insert -> string {
        PER_ENTITY_TYPE_STRING :: #string DONE
            case %1;
                destroy_entity(entity_manager, cast(*%1) entity);
        DONE

        sb: String_Builder;
        sbprint(*sb, "if entity.type == {\n");
        for type : ENTITY_TYPES {
            sbprint(*sb, PER_ENTITY_TYPE_STRING, type.(*Type_Info_Struct).name);
        }
        sbprint(*sb, "}\n");
        return builder_to_string(*sb);
    }
}

//------------------------------ Entity Handles ------------------------------ 

make_handle :: (entity: *$Entity_Type/Entity) -> Entity_Handle(Entity_Type) {
    return .{entity.manager, entity, entity.locator, entity.id};
}

make_dynamic_handle :: (entity: *$Entity_Type/Entity) -> Dynamic_Entity_Handle {
    return .{Entity_Type, entity.manager, entity, entity.locator, entity.id};
}

resolve :: (handle: *Entity_Handle) -> bool, *handle.Entity_Type {
    bucket := bucket_for_entity_type(handle.manager, handle.Entity_Type);
    is_valid_entity := bucket_array_is_entry(bucket, handle.locator);

    if is_valid_entity {
        entity := bucket_array_find_pointer(bucket, handle.locator);
        if entity.id == handle.id {
            handle.entity = entity;
            return true, entity;
        }
    }

    return false, null;
}

resolve :: (handle: *Dynamic_Entity_Handle) -> bool, *Entity {
    #insert -> string {
        PER_ENTITY_TYPE_STRING :: #string DONE
            case %1;
            bucket := bucket_for_entity_type(handle.manager, %1);
            is_valid_entity := bucket_array_is_entry(bucket, handle.locator);

            if is_valid_entity {
                entity := bucket_array_find_pointer(bucket, handle.locator);
                if entity.id == handle.id {
                    handle.entity = entity;
                    return true, entity;
                }
            }

            return false, null;
        DONE

        sb: String_Builder;
        sbprint(*sb, "if handle.type == {\n");
        for type : ENTITY_TYPES {
            sbprint(*sb, PER_ENTITY_TYPE_STRING, type.(*Type_Info_Struct).name);
        }
        sbprint(*sb, "case;\nreturn false, null;\n");
        sbprint(*sb, "}\n");
        return builder_to_string(*sb);
    }
}

#placeholder NUM_ENTITY_TYPES;
#placeholder ENTITY_TYPES;
ENTITIES_PER_BUCKET :: 64;

#scope_file


bucket_for_entity_type :: (using entity_manager: *Entity_Manager, $entity_type: Type) -> *Bucket_Array(entity_type, ENTITIES_PER_BUCKET, true) {
    #insert -> string {
        return sprint("return *by_type._%1;\n", entity_type.(*Type_Info_Struct).name);
    }
}

#import "Basic";
#import "Math";
#import "Bucket_Array";
