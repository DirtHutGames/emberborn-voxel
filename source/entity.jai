Entity :: struct {
    name:       string;
    type:       Type;
    locator:    Bucket_Locator;

    position:   Vector2;
    manager:    *Entity_Manager;
}

Entity_Manager :: struct {
    all: [..] Entity;
    by_type: Entity_Storage;
}

entity_manager: Entity_Manager;

spawn_entity :: (using entity_manager: *Entity_Manager, $entity_type: Type) -> *entity_type {
    assert(entity_type.(*Type_Info).type == .STRUCT);

    bucket := bucket_for_entity_type(entity_manager, entity_type);

    locator, ptr := bucket_array_add(bucket, .{});

    ptr.manager = entity_manager;
    ptr.locator = locator;

    array_add(*all, ptr);

    return ptr;
}

destroy_entity :: (using entity_manager: *Entity_Manager, entity: $Entity_Type/Entity) {
    assert(is_entity_type(Entity_Type));

    bucket := bucket_for_entity_type(entity_manager, Entity_Type);

    bucket_array_remove(bucket, entity.locator);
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

#placeholder NUM_ENTITY_TYPES;
#placeholder ENTITY_TYPES;
#placeholder Entity_Storage;
ENTITIES_PER_BUCKET :: 64;

#scope_file


bucket_for_entity_type :: (using entity_manager: *Entity_Manager, $entity_type: Type) -> *Bucket_Array(entity_type, ENTITIES_PER_BUCKET, true) {
    #insert -> string {
        return sprint("return *by_type._%1;\n", entity_type.(*Type_Info_Struct).name);
    }
}

is_entity_type :: (type: Type) -> bool {
    #import "Compiler";
    return is_subclass_of(cast(*Type_Info) type, "Entity");
}

#import "Basic";
#import "Math";
#import "Bucket_Array";
