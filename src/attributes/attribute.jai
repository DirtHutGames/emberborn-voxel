Attribute :: struct {
    // base value of attribute, declared on creation of owner
    base_value:         float;
    // flat modification of base value, stems from various, likely permanent sources
    flat_mod:           float;
    // percentage modification of base value, all sources of this are added up and applied to base value
    add_mod:            float;
    // multiplicative modification of base value, all sources are multiplied amongst each other and then multiply base value
    mult_mod:           float;
    // value that will be of interest when an attribute will be queried during gameplay
    value:              float;
}

Modifier_Type :: enum {
    Flat;
    Add;
    Mult;
}

set_base_value :: (attribute: *Attribute, value: float) {
    attribute.base_value = value;
    attribute.value = calculate_value(attribute);
}

add_modifier :: (attribute: *Attribute, value: float, type: Modifier_Type){
    //it is important to not have 0 value, is 0 ends up in a multiplier it canot be removed for it has no inverse. nullification cannot live on attributes 
    //and must be applied through different buffs
    if ensure(value != 0) then return;
    if type == {
        case Modifier_Type.Flat;
            attribute.flat_mod += value;
        case Modifier_Type.Add;
            attribute.add_mod += value;
        case Modifier_Type.Mult;
            attribute.mult_mod = attribute.mult_mod * value;
    }
    attribute.value = calculate_value(attribute);
}

remove_modifier :: (attribute: *Attribute, value: float, type: Modifier_Type) {
    //see add modifier
    if ensure(value != 0) then return;
    if type == {
        case Modifier_Type.Flat;
            attribute.flat_mod -= value;
        case Modifier_Type.Add;
            attribute.add_mod -= value;
        case Modifier_Type.Mult;
            attribute.mult_mod = attribute.mult_mod * (1/value);
    }
    attribute.value = calculate_value(attribute);
}

calculate_value :: (attribute: *Attribute) -> value: float {
    return (attribute.base_value + attribute.flat_mod) * (1 + attribute.add_mod) * (1 + attribute.mult_mod);
}

