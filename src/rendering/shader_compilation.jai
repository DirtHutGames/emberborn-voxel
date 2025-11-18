// This is not currently loaded by the Render module but is instead a utility file
// that can be separately loaded by metaprograms to build shaders

compile_shaders :: (base_directory: string, debug_symbols := false) -> bool {
    source_dir := tprint("%/source", base_directory);
    output_dir := tprint("%/compiled", base_directory);

    #if OS == .WINDOWS {
        shader_compiler := "utils/win/slang/slangc.exe";
    } else #if OS == .LINUX {
        shader_compiler := "slangc";
        return false;
    } else #if OS == .MACOS {
        shader_compiler := "slangc";
    } else {
        #assert false, "Vulkan shader compilation is not supported in this platform";
    }
    //assert(file_exists(shader_compiler), "%", shader_compiler);

    if file_exists(output_dir) delete_directory(output_dir);
    make_directory_if_it_does_not_exist(output_dir, recursive=true);

    success := true;
    for file_list(source_dir) {
        if ends_with(it, "_vs.slang") || ends_with(it, "_ps.slang") || ends_with(it, "_cs.slang") {
            success &= compile_shader(shader_compiler, it, output_dir, debug_symbols);
        }
    }

    if success {
        log("Shader compilation succeeded!");
    } else {
        log_error("Shader compilation failed! Check the log for details");
    }

    return true;
}

compile_shader :: (shader_compiler: string, shader_path: string, output_directory: string, debug_symbols: bool) -> bool {
    filename := path_filename(shader_path);

    shader_type: string;
    if ends_with(shader_path, "_vs.slang") {
        shader_type = "-stage vertex";
    } else if ends_with(shader_path, "_ps.slang") {
        shader_type = "-stage pixel";
    } else if ends_with(shader_path, "_cs.slang") {
        shader_type = "-stage compute";
    }

    if shader_type.count == 0 {
        log_error("Failed to compile shader %. Unable to detect shader type. Ensure the shader ends with the correct suffix!", shader_path);
        return false;
    }


    debug_arg := ifx debug_symbols then "-emit-spirv-directly -g2" else "";
    output_path := tprint("%/%.spv", output_directory, path_strip_extension(filename));
    compiler_command := string.[
        shader_compiler,
        "-DVULKAN=1",
        "-profile sm_6_0",
        "-capability spirv_1_6",
        "-target spirv",
        "-lang slang",
        "-fvk-invert-y",
        "-force-glsl-scalar-layout",
        "-matrix-layout-row-major",
        debug_arg,
        shader_type,
        "-entry main",
        shader_path,
        "-o",
        output_path,
    ];

    log("Compiling % to % (%)", filename, output_path, join(..compiler_command, separator=" "));
    result := run_command(..compiler_command, arg_quoting=Process_Argument_Quoting.NEVER_QUOTE);
    if result.exit_code != 0 {
        return false;
    }

    return true;
}

#import "File";
#import "File_Utilities";
#import "Process";
#import "String";
