OUTPUT_EXECUTABLE_NAME := "emberborn";

#run {
    set_build_options_dc(.{do_output = false});

    args := get_build_options().compile_time_command_line;

    cpu_target := CPU;
    os_target  := OS;

    log("Compiling for % %", os_target, cpu_target);

    enable_profiler: bool = true;

    plugins_to_create: [..] Plugin_To_Create;
    if enable_profiler {
        array_add(*plugins_to_create, .{name = "tracy"});
    }


    build_output_directory := "bin/other";
    if os_target == {
        case .WINDOWS;
            build_output_directory = "bin/win";
        case .LINUX;
            build_output_directory = "bin/linux";
        case .MACOS;
            build_output_directory = "bin/macos";
        case;
            assert(false);
    }

    make_directory_if_it_does_not_exist(build_output_directory, recursive=true);

    w := compiler_create_workspace("Target workspace");
    options := get_build_options(w);

    #if #exists(JAILS_DIAGNOSTICS_BUILD) options.output_type = .NO_OUTPUT;

    copy_commonly_propagated_fields(get_build_options(), *options);
    options.cpu_target = cpu_target;
    options.os_target  = os_target;
    options.backend = .LLVM;
    options.output_executable_name = OUTPUT_EXECUTABLE_NAME;

    enable_optimizations := false;

    if enable_optimizations {
        options.backend = .LLVM;
        set_optimization(*options, .VERY_OPTIMIZED);
    }

    options.output_path = build_output_directory;

    linker_args: [..]string;
    {
        for options.additional_linker_arguments {
            array_add(*linker_args, it);
        }
        // vulkan memory allocator depends on this
        // if tracy is enabled, we should not double link this.
        #if OS == .WINDOWS {
            if !enable_profiler then array_add(*linker_args, "libcpmt.lib");
        }

        // when compiling on linux we need to link to gcc std c++ and error handling libraries.
        #if OS == .LINUX {
            compiler_add_library_search_directory(gcc_lib_dir());
            array_add(*linker_args, gcc_link("libstdc++.so"));
            array_add(*linker_args, gcc_link("libgcc_eh.a"));
        }
    }
    options.additional_linker_arguments = linker_args;

    set_build_options(options, w);

    intercept_flags: Intercept_Flags;

    init_plugins(plugins_to_create, *plugins, w);

    for plugins if it.before_intercept it.before_intercept(it, *intercept_flags);

    compiler_begin_intercept(w, intercept_flags);

    for plugins if it.add_source it.add_source(it);

    add_build_file("src/main.jai", w);

    message_loop();

    compiler_end_intercept(w);

    for plugins if it.finish   it.finish  (it);
    for plugins if it.shutdown it.shutdown(it);

    copy_module_libraries_to_target(options);
};

gcc_link :: (lib: string) -> string {
    cmd: [] string = .["gcc", "-print-libgcc-file-name"];
    process_result, output_string, error_string, timeout_reached := run_command(..cmd, capture_and_return_output = true);

    return tprint("%/%", path_strip_filename(output_string), lib);
}

gcc_lib_dir :: () -> string {
    #import "Process";
    #import "String";

    cmd: [] string = .["gcc", "-print-libgcc-file-name"];
    process_result, output_string, error_string, timeout_reached := run_command(..cmd, capture_and_return_output = true);

    return path_strip_filename(output_string);
}

message_loop :: () {
    while true {
        message := compiler_wait_for_message();

        for plugins if it.message it.message(it, message);

        if message.kind == {
            case .TYPECHECKED;
                 typechecked := cast(*Message_Typechecked) message;
                for typechecked.structs {
                    note_struct(it.expression);
                }

                for tc: typechecked.procedure_headers {
                    header := tc.expression;

                    if has_note(header, "RegisterInputAction") {
                        array_add(*key_mapped_actions, header);
                    }
                }
            case .PHASE;
                phase := cast(*Message_Phase) message;
                if phase.phase == .TYPECHECKED_ALL_WE_CAN {
                    if !generated_entities {
                        generate_entities(message.workspace);
                        generated_entities = true;
                    }

                    if !generated_keymap_actions {
                        generate_keymap_actions(message.workspace);
                        generated_keymap_actions = true;
                    }
                }

            case .ERROR;
                exit(1);

            case .COMPLETE;
                break;
        }
    }
}

note_struct :: (code_struct: *Code_Struct) {
    if is_subclass_of(code_struct.defined_type, "Entity") {
        name := code_struct.defined_type.name;
        array_add_if_unique(*entity_type_names, name);
    }
}

plugins: [..] *Metaprogram_Plugin;

generated_entities: bool = false;
entity_type_names: [..] string;

generate_entities :: (w: Workspace) {
    INSERT_STRING :: #string DONE
    ENTITY_TYPES :: Type.[%1];
    DONE

    quick_sort(entity_type_names, compare_strings);

    type_names := join(..entity_type_names, ", ");
    build_string := sprint(INSERT_STRING, type_names);

    add_build_string(build_string, w);
}

copy_module_libraries_to_target :: (target_options: Build_Options) {
    dir_list :: (path: string, recursive := false) -> [] string {
        dirs: [..] string;

        visitor :: (info: *File_Visit_Info, user_data: *[..] string) {
            array_add(user_data, copy_string(info.full_name));
        }

        visit_files(path, recursive, *dirs, visitor, visit_files=false, visit_directories=true);
        return dirs;
    }

    push_allocator(temp);

    module_directories := dir_list("modules", recursive=false);
    for module : module_directories {
        #if OS == {
            case .WINDOWS;
                os_name := "win";
                lib_ext := ".dll";
            case .MACOS;
                os_name := "macos";
                lib_ext := ".dylib";
            case .LINUX;
                os_name := "linux";
                lib_ext := ".so";
        }
        module_lib_dir_name := tprint("%/%", module, os_name);
        if is_directory(module_lib_dir_name) {

            module_binary_list := file_list(module_lib_dir_name);
            for binary : module_binary_list {
                if ends_with(binary, lib_ext) {
                    copy_file(binary, tprint("%/%", target_options.output_path, path_filename(binary)));
                }
            }
        }
    }
}

has_note :: (header: *Code_Procedure_Header, note: string) -> bool {
    for header.notes  if it.text == note  return true;
    return false;
}

key_mapped_actions: [..] *Code_Procedure_Header;
generated_keymap_actions := false;

KEYMAP_ACTION_INSERT :: #string DONE
    array_add(*key_map.actions, .{action_name = "%1", proc = %1});
DONE

generate_keymap_actions :: (w: Workspace) {
    builder: String_Builder;
    defer free_buffers(*builder);

    print_to_builder(*builder, "register_all_input_actions :: (key_map: *Keymap) {\n");
    print_to_builder(*builder, "    key_map.actions.allocator = arena_allocator(persistent_arena);\n");
    print_to_builder(*builder, "    array_reserve(*key_map.actions, %);\n", key_mapped_actions.count);
    for mapped_action : key_mapped_actions {
        assert(mapped_action.arguments.count == 2,
            "Mapped input action '%' doesn't have any parameters! Expected signature: (world: *World, key_state: Key_Current_State) -> ()", mapped_action.name);

        assert(mapped_action.arguments[0].type_inst.result.type == .POINTER,
            "Mapped input action '%' has incorrect parameter types! Expected signature: (world: *World, key_state: Key_Current_State) -> ()", mapped_action.name);

        assert(mapped_action.arguments[1].type_inst.result.type == .ENUM,
            "Mapped input action '%' has incorrect parameter types! Expected signature: (world: *World, key_state: Key_Current_State) -> ()", mapped_action.name);

        enum_type := cast(*Type_Info_Enum) mapped_action.arguments[1].type_inst.result;

        assert(enum_type.name == "Key_Current_State",
            "Mapped input action '%' has incorrect parameter types! Expected signature: (key_state: Key_Current_State) -> ()", mapped_action.name);

        assert(mapped_action.returns.count == 0,
            "Mapped input action '%' has a return type! Expected signature: (key_state: Key_Current_State) -> ()", mapped_action.name);

        print_to_builder(*builder, KEYMAP_ACTION_INSERT, mapped_action.name);
    }
    print_to_builder(*builder, "}\n");

    build_string := builder_to_string(*builder);
    add_build_string(build_string, w);
}

#import "Basic";
#import "Compiler";
#import "String";
#import "Sort";
#import "File";
#import "File_Utilities";
#import "Metaprogram_Plugins";
#import "Process";