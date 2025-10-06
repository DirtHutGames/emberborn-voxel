Program_Args :: struct {
    server := true;
    client := false;
}
g_program_args: Program_Args;
g_program_args_set: Is_Set(Program_Args);

parse_cmd_line :: () {
    push_scoped_temp_alloc(scratch_arena);

    success, args, is_set := parse_arguments(Program_Args);
    if !success {
        log_error("Failed to parse command line arguments");
        exit(1);
    }
    g_program_args = args;
    g_program_args_set = is_set;
}
