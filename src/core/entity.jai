Entity_ID :: #type,distinct s32;

Entity_Flags :: enum_flags u32 {
    NONE                    :: 0;
    REPLICATE_TO_CLIENT     :: 1 << 0;
}

Entity :: struct {
    // The name of the entity
    name:       Name;
    // Unique identifier for this entity
    id:         Entity_ID;
    // Entity flags
    flags:      Entity_Flags;
    // Position of this entity in worldspace
    position:   Position;
}

// call `as_base_entity` at compile time inside the body of every entity struct type to setup
// any relevant compile-time metadata on the struct
as_base_entity :: (entities_per_bucket: s64 = 16) -> string #compile_time {
    sb: String_Builder;
    sbprint(*sb, "#as using _base_entity: Entity;\n ENTITIES_PER_BUCKET :: %;\n", entities_per_bucket);
    return builder_to_string(*sb);
}

Entity_Manager :: struct {
    all:        [..] Dynamic_Entity_Handle;
    by_type:    Entity_Storage;
    next_id:    Entity_ID;
}

Entity_Storage :: struct {
    #insert -> string {
        sb: String_Builder;
        for ENTITY_TYPES {
            print_to_builder(*sb, "_%1: Bucket_Array(%1, %1.ENTITIES_PER_BUCKET, true);\n", it);
        }
        return builder_to_string(*sb);
    }
}


Entity_Handle_Base :: struct(Entity_Type: Type) {
    // pointer to the entity manager which owns the pointed-to entity
    manager:            *Entity_Manager;
    // cached pointer to the entity
    #as using entity:   *Entity_Type;
    // where to find the entity in its type's storage.
    locator:            Bucket_Locator;
    // id of the entity when the handle was created:
    entity_id:          Entity_ID;
}

Entity_Handle :: struct($Entity_Type: Type) {
    #as using base:     Entity_Handle_Base(Entity_Type);
}

Dynamic_Entity_Handle :: struct {
    #as using base:     Entity_Handle_Base(Entity);
    // dynamic type of this entity handle
    type:               Type;
}

Weak_Entity_Handle :: Dynamic_Entity_Handle;

//------------------------------ Spawning Entities ------------------------------ 

spawn_entity :: (using entity_manager: *Entity_Manager, $entity_type: Type) -> Entity_Handle(entity_type) {
    ptr, locator := alloc_entity(*by_type, entity_type, next_id);

    handle := make_handle(entity_manager, ptr, locator);
    handle.manager = entity_manager;
    handle.locator = locator;

    array_add(*all, make_dynamic(handle));

    next_id += 1;

    return handle;
}

spawn_entity_dynamic :: (using entity_manager: *Entity_Manager, entity_type: Type) -> Dynamic_Entity_Handle {
    #insert #run generate_switch_on_entity_type("entity_type", "return make_dynamic(spawn_entity(entity_manager, %1));\n");
    return .{};
}

alloc_entity :: (using entity_storage: *Entity_Storage, $entity_type: Type, id: Entity_ID) -> (*entity_type, Bucket_Locator) {
    assert(entity_type.(*Type_Info).type == .STRUCT);

    bucket := bucket_for_entity_type(entity_storage, entity_type);

    locator, ptr := bucket_array_add(bucket, .{});

    ptr.id = id;
    return ptr, locator;
}

alloc_entity_dynamic :: (entity_storage: *Entity_Storage, entity_type: Type, id: Entity_ID) -> *Entity {
    #insert #run generate_switch_on_entity_type("entity_type", "return alloc_entity(entity_storage, %1, id);\n");
    return null;
}

//------------------------------ Destroying Entities ------------------------------ 

destroy_entity :: (using entity_manager: *Entity_Manager, entity: Entity_Handle) {
    bucket := bucket_for_entity_type(*entity_manager.by_type, entity.Entity_Type);

    bucket_array_remove(bucket, entity.locator);
    for all {
        if it.entity == entity.entity {
            remove it;
            break;
        }
    }
}

destroy_entity_dynamic :: (using entity_manager: *Entity_Manager, entity: Dynamic_Entity_Handle) {
    #insert #run generate_switch_on_entity_type("entity.type", "destroy_entity(entity_manager,  make_handle(entity, %1));\n");
}

//------------------------------ Copying Entities ------------------------------ 

copy_entity :: (dest: *$T/Entity, source: *T) {
    should_copy_member :: (member: Type_Info_Struct_Member) -> bool {
        if test_flag_bit(member.flags, .CONSTANT) return false;
        return true;
    }

    #insert -> string {
        sb: String_Builder;
        for member : T.(*Type_Info_Struct).members {
            if should_copy_member(member) {
                sbprint(*sb, "dest.%1 = source.%1;\n", member.name);
            }
        }
        return builder_to_string(*sb);
    }
}

copy_entity_dynamic :: (entity_type: Type, dest: *Entity, source: *Entity) {
   #insert #run generate_switch_on_entity_type("entity_type", "copy_entity(cast(*%1) dest, cast(*%1) source);\n");
}

//------------------------------ Entity Handles ------------------------------ 

make_handle :: (entity_manager: *Entity_Manager, entity: *$Entity_Type/Entity, locator: Bucket_Locator) -> Entity_Handle(Entity_Type) {
    return .{.{entity_manager, entity, locator, entity.id}};
}

make_handle :: (dynamic_handle: Dynamic_Entity_Handle, $Entity_Type: Type) -> Entity_Handle(Entity_Type) {
    assert(dynamic_handle.type == Entity_Type, "Attempted to create a strongly typed entity handle from a weak handle of an incompatible entity type! (from % to %)", dynamic_handle.type, Entity_Type);
    // It is safe to cast the base of the entity handle into the passed in entity type as we've asserted they are compatible.
    return .{ base = cast,force (Entity_Handle_Base(Entity_Type)) dynamic_handle.base };
}

make_dynamic_handle :: (entity_manager: *Entity_Manager, entity: *$Entity_Type/Entity, locator: Bucket_Locator) -> Dynamic_Entity_Handle {
    return .{.{entity_manager, entity, locator, entity.id}, Entity_Type};
}

make_dynamic :: (handle: Entity_Handle) -> Dynamic_Entity_Handle {
    return .{ type = handle.Entity_Type, base = cast,force (Entity_Handle_Base(Entity)) handle.base };
}

resolve :: (handle: *Entity_Handle) -> bool, *handle.Entity_Type {
    bucket := bucket_for_entity_type(*handle.manager.by_type, handle.Entity_Type);
    is_valid_entity := bucket_array_is_entry(bucket, handle.locator);

    if is_valid_entity {
        entity := bucket_array_find_pointer(bucket, handle.locator);
        if entity.id == handle.entity_id {
            handle.entity = entity;
            return true, entity;
        }
    }

    handle.entity = null;
    return false, null;
}

resolve :: (handle: *Dynamic_Entity_Handle) -> bool, *Entity {
    PER_ENTITY_TYPE_STRING :: #string DONE
        success, entity: = resolve(*make_handle(handle, %1));
        handle.entity = entity;
        return success, entity;
    DONE

    #insert #run generate_switch_on_entity_type("handle.type", PER_ENTITY_TYPE_STRING);

    return false, null;
}

#placeholder NUM_ENTITY_TYPES;
#placeholder ENTITY_TYPES;

#scope_file

bucket_for_entity_type :: (using entity_manager: *Entity_Storage, $entity_type: Type) -> *Bucket_Array(entity_type, entity_type.ENTITIES_PER_BUCKET, true) {
    #insert -> string {
        return sprint("return *_%1;\n", entity_type.(*Type_Info_Struct).name);
    }
}

generate_switch_on_entity_type :: (entity_type_string: string, insert_string: string) -> string {
    sb: String_Builder;
    sbprint(*sb, "if % == {\n", entity_type_string);
    for type : ENTITY_TYPES {
        type_string := type.(*Type_Info_Struct).name;
        sbprint(*sb, "\tcase %1;\n", type_string);
        sbprint(*sb, "\t\t");
        sbprint(*sb, insert_string, type_string);
    }
    sbprint(*sb, "}\n");
    return builder_to_string(*sb);
}


#import "Basic";
#import "Math";
#import "Bucket_Array";
