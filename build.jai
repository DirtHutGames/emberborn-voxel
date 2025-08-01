OUTPUT_EXECUTABLE_NAME := "embercore";

#run {
    set_build_options_dc(.{do_output = false});

    args := get_build_options().compile_time_command_line;

    target_x64 := array_find(args, "-x64");

    cpu_target := CPU;
    os_target  := OS;
    if target_x64  cpu_target = .X64;

    log("Compiling for % %", os_target, cpu_target);

    build_output_directory := "";

    w := compiler_create_workspace("Target workspace");
    options := get_build_options(w);
    copy_commonly_propagated_fields(get_build_options(), *options);
    options.cpu_target = cpu_target;
    options.os_target  = os_target;
    options.output_executable_name = OUTPUT_EXECUTABLE_NAME;

    options.output_path = build_output_directory;

    set_build_options(options, w);

    compiler_begin_intercept(w);
    add_build_file("source/main.jai", w);

    while true {
        message := compiler_wait_for_message();
        if message.kind == {
            case .PHASE;

            case .ERROR;
                exit(1);

            case .COMPLETE;
                break;
        }
    }
    compiler_end_intercept(w);
};


#import "Basic";
#import "Compiler";
