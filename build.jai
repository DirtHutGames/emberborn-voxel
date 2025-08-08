OUTPUT_EXECUTABLE_NAME := "emberborn";

#run {
    set_build_options_dc(.{do_output = false});

    args := get_build_options().compile_time_command_line;

    cpu_target := CPU;
    os_target  := OS;

    log("Compiling for % %", os_target, cpu_target);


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
    copy_commonly_propagated_fields(get_build_options(), *options);
    options.cpu_target = cpu_target;
    options.os_target  = os_target;
    // default to compiling with the x64 backend as it is usually much faster than llvm
    options.backend = .X64;
    options.output_executable_name = OUTPUT_EXECUTABLE_NAME;

    options.output_path = build_output_directory;

    set_build_options(options, w);

    compiler_begin_intercept(w);
    add_build_file("source/main.jai", w);

    message_loop();

    compiler_end_intercept(w);

    copy_module_libraries_to_target(options);
};

message_loop :: () {
    while true {
        message := compiler_wait_for_message();
        if message.kind == {
            case .TYPECHECKED;
                typechecked := cast(*Message_Typechecked) message;
                for typechecked.structs {
                    note_struct(it.expression);
                }
            case .PHASE;
                phase := cast(*Message_Phase) message;
                if phase.phase == .TYPECHECKED_ALL_WE_CAN {
                    if !generated_entities {
                        generate_entities(message.workspace);
                        generated_entities = true;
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

generated_entities: bool = false;
entity_type_names: [..] string;

generate_entities :: (w: Workspace) {
    INSERT_STRING :: #string DONE
    NUM_ENTITY_TYPES :: %1;
    ENTITY_TYPES: [NUM_ENTITY_TYPES] Type : .[%2];
    Entity_Storage :: struct {
        %3
    }
    DONE

    quick_sort(entity_type_names, compare_strings);

    type_names := join(..entity_type_names, ", ");
    storage_string: string;
    {
        sb: String_Builder;
        for entity_type_names {
            print_to_builder(*sb, "_%1: Bucket_Array(%1, ENTITIES_PER_BUCKET, true);\n", it);
        }
        storage_string = builder_to_string(*sb);
    }

    build_string := sprint(INSERT_STRING, entity_type_names.count, type_names, storage_string);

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

#import "Basic";
#import "Compiler";
#import "String";
#import "Sort";
#import "File";
#import "File_Utilities";
