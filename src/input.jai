// Modifier_Flags :: struct {
//     shift_pressed   := false;
//     control_pressed := false;
//     alt_pressed     := false;
// }

Keymap_Action_Info :: struct {
    action_name:    string;
    proc:           #type (world: *World, key_state: Key_Current_State) -> ();
}
Key_Mapping :: struct {
    key_code:       Key_Code;
    modifier_flags: Modifier_Flags;
    action_info:    *Keymap_Action_Info;
}

Keymap :: struct {
    mappings:   [..] Key_Mapping;
    actions:    [..] Keymap_Action_Info;
}

Queued_Action :: struct {
    key_state:   Key_Current_State;
    proc:       #type (world: *World, key_state: Key_Current_State) -> ();
}

global_key_map: Keymap;
// Queue up input actions that are processed on non-fixed ticks.
// the engine will process all those events on the next fixed-tick.
queued_actions: Table(*World, [..] Queued_Action);

load_key_mappings_from_file :: (filename: string) -> bool{

    handler: Text_File_Handler;

    scoped_temp_alloc(scratch_arena);

    start_file(*handler, "keymap", filename, false,, arena_allocator(scratch_arena));
    if handler.failed {
        return false;
    }

    while true {
        line, cont := consume_next_line(*handler);
        if !cont break;

        key_binding, rhs := break_by_spaces(line);
        if !rhs {
            error(handler, "Expected a space between the keymap and the action");
            return false;
        }

        mapping: Key_Mapping;
        for *global_key_map.actions {
            if it.action_name == rhs {
                mapping.action_info = it;
            }
        }
        if mapping.action_info == null {
            error(handler, "Unknown input action found %!", rhs);
            continue;
        }

        modifier_flags, key_code, success := parse_key_binding(handler, key_binding);
        if !success {
            return false;
        }

        mapping.key_code = xx key_code;
        mapping.modifier_flags = modifier_flags;
        array_add(*global_key_map.mappings, mapping,, arena_allocator(persistent_arena));
    }

    return true;
}

queue_keymap_actions :: (world: *World) {
    world_queued_actions := table_find_pointer(*queued_actions, world);
    if !world_queued_actions {
        _temp : [..] Queued_Action;
        world_queued_actions = table_add(*queued_actions, world, _temp,, arena_allocator(world.arena));
    }

    for global_key_map.mappings {
        // check that it's either down or start, sometimes key states reset between frames and end up restarting even though they were held...
        input_state := check_input_state(it.key_code, it.modifier_flags);
        if input_state != .NONE {
            if !it.action_info.proc {
                log_error("Action '%' has no function bound!", it.action_info.action_name);
                continue;
            }

            array_add(world_queued_actions, .{ input_state, it.action_info.proc },, arena_allocator(world.arena));
        }
    }
}

process_keymap_actions :: (world: *World) {
    world_queued_actions := table_find_pointer(*queued_actions, world);
    assert(world_queued_actions != null, "Did you forget to call queue keymap actions before process?");

    for world_queued_actions.* {
        it.proc(world, it.key_state);
    }

    array_reset_keeping_memory(world_queued_actions);
}

#scope_file

check_input_state :: (key_code: Key_Code, modifiers: Modifier_Flags) -> Key_Current_State {
    key_state := hal_input_button_states[key_code];
    shift_state := hal_input_button_states[Key_Code.SHIFT];
    ctrl_state := hal_input_button_states[Key_Code.CTRL];
    alt_state := hal_input_button_states[Key_Code.ALT];

    if key_state == .NONE {
        return key_state;
    }

    if modifiers.shift_pressed {
        if shift_state == .NONE {
            key_state = .NONE;
        }
    } else {
        if shift_state != .NONE {
            key_state = .NONE;
        }
    }

    if modifiers.alt_pressed {
        if alt_state == .NONE {
            key_state = .NONE;
        }
    } else {
        if alt_state != .NONE {
            key_state = .NONE;
        }
    }

    if modifiers.ctrl_pressed {
        if ctrl_state == .NONE {
            key_state = .NONE;
        }
    } else {
        if ctrl_state != .NONE {
            key_state = .NONE;
        }
    }

    return key_state;
}

parse_key_binding :: (handler: Text_File_Handler, key_binding: string) -> Modifier_Flags, Key_Code, bool {
    modifier_flags: Modifier_Flags;

    // make a copy of the string view so we can advance the data pointer
    key_string := key_binding;
    // parse all the modifiers:
    while true {
        // if the count is less than 2 we cannot possibly have a modifier here
        if key_string.count < 2 break;
        // if the second char isn't a dash, this also can't be a modifier
        if key_string[1] != #char "-" break;

        mod_char := key_string[0];
        advance(*key_string, 2);

        if mod_char == #char "S" {
            modifier_flags.shift_pressed = true;
        } else if mod_char == #char "C" {
            modifier_flags.ctrl_pressed = true;
        } else if mod_char == #char "A" {
            modifier_flags.alt_pressed = true;
        } else {
            error(handler, "Unknown modifier key %");
            return modifier_flags, 0, false;
        }
    }


    if key_string.count == 0 {
        error(handler, "Missing keycode after modifier flags.");
        return modifier_flags, 0, false;
    }

    key_code: Key_Code;
    if key_string == {
        case "Space";   key_code = .SPACEBAR;
        case "Esc";     key_code = .ESCAPE;
        case "Enter";   key_code = .ENTER;
        case "Tab";     key_code = .TAB;
        case "MB1";     key_code = .MOUSE_BUTTON_LEFT;
        case "MB2";     key_code = .MOUSE_BUTTON_RIGHT;
        case "F1";      key_code = .F1;
        case "F2";      key_code = .F2;
        case "F3";      key_code = .F3;
        case "F4";      key_code = .F4;
        case "F5";      key_code = .F5;
        case "F6";      key_code = .F6;
        case "F7";      key_code = .F7;
        case "F8";      key_code = .F8;
        case "F9";      key_code = .F9;
        case "F10";      key_code = .F10;
        case "F11";      key_code = .F11;
        case "F12";      key_code = .F12;
        case;           key_code = .UNKNOWN;
    }


    if key_code != .UNKNOWN {
        return modifier_flags, key_code, true;
    }

    // only single-char keys are possible
    key_char: u32 = xx key_string[0];

    // if the char is lowercase, we have to make it uppercase since the keycodes map numerically to the uppercase characters
    if key_char >= #char "a" && key_char <= #char "z" {
        key_char += cast,trunc(u32) (#char "A" - #char "a");
    }

    // single char codes can only be letter or digit.
    assert((key_char >= #char "A" && key_char <= #char "Z")
        || (key_char >= #char "0" && key_char <= #char "9"));

    // ascii key codes are offset by 32:
    key_char += 32;

    return modifier_flags, cast(Key_Code) key_char, true;
}

#import "System";
#import "Text_File_Handler";
