
Player :: struct {
    #as using entity: Entity;
}

main :: () {
    p := spawn_entity(*entity_manager, Player);

    p2 := spawn_entity_dynamic(*entity_manager, Player);

    destroy_entity(*entity_manager, p);

    destroy_entity_dynamic(*entity_manager, p2);
}


#load "utils.jai";
#load "entity.jai";
