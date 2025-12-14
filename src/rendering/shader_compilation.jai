compile_all_shaders :: (base_directory: string, debug_symbols := false) -> bool {
    source_dir := tprint("%/source", base_directory);
    output_dir := tprint("%/compiled", base_directory);

    if file_exists(output_dir) delete_directory(output_dir);
    make_directory_if_it_does_not_exist(output_dir, recursive=true);

    success := true;
    for file_list(source_dir) {
        if ends_with(it, ".slang") {
            compiled := compile_shader(it, output_dir, debug_symbols);
            if !compiled {
                success = false;
                log_error("Failed to compile shader %", it);
            }
        }
    }

    if success {
        log("Shader compilation succeeded!");
    } else {
        return false;
    }

    return true;
}

compile_shader :: (shader_path: string, output_directory: string, debug_symbols: bool) -> bool {
    if !global_session then create_session();

    auto_release_temp();
    push_allocator(temp);

    filename := path_filename(shader_path);

    log("Compiling shader %...", shader_path);

    options: [..] slang.CompilerOptionEntry;
    array_add(*options, .{
        slang.CompilerOptionName.Language, .{
            slang.CompilerOptionValueKind.String, 0, 0, "slang", null
        }
    });

    array_add(*options, .{
        slang.CompilerOptionName.Capability, .{
            slang.CompilerOptionValueKind.Int, xx slang.IGlobalSession_findCapability(global_session, "spirv_1_6"), 0, null, null
        }
    });
    array_add(*options, .{
        slang.CompilerOptionName.GLSLForceScalarLayout, .{
            slang.CompilerOptionValueKind.Int, 1, 0, null, null
        }
    });
    array_add(*options, .{
        slang.CompilerOptionName.VulkanInvertY, .{
            slang.CompilerOptionValueKind.Int, 1, 0, null, null
        }
    });

    if debug_symbols {
        array_add(*options, .{
            slang.CompilerOptionName.DebugInformation, .{
                slang.CompilerOptionValueKind.Int, 2, 0, null, null
            }
        });
    }

    target_desc := slang.TargetDesc.{
        format = .SLANG_SPIRV,
        profile = slang.IGlobalSession_findProfile(global_session, "sm_6_0"),
        forceGLSLScalarBufferLayout = true,
        flags = xx slang.SLANG_TARGET_FLAG.GENERATE_SPIRV_DIRECTLY,
        compilerOptionEntries = options.data,
        compilerOptionEntryCount = xx options.count,
    };

    search_paths := (*u8).["assets/shaders/source"];

    session_desc := slang.SessionDesc.{
        targets = *target_desc,
        targetCount = 1,
        defaultMatrixLayoutMode = .ROW_MAJOR,
        searchPaths = search_paths.data,
        searchPathCount = xx search_paths.count,
        compilerOptionEntries = options.data,
        compilerOptionEntryCount = xx options.count,
    };

    session: *slang.ISession;
    slang.IGlobalSession_createSession(global_session, *session_desc, *session);

    diagnostic_blob: *slang.IBlob;
    slang_module := slang.ISession_loadModule(session, temp_c_string(shader_path), *diagnostic_blob);
    if diagnostic_blob then log_diagnostic_blob(diagnostic_blob);
    if !slang_module then return false;

    entry_points: [..] *slang.IEntryPoint;
    {
        main := array_add(*entry_points);
        slang.IModule_findEntryPointByName(slang_module, "main", main);
    }

    components: [..] *slang.IComponentType;
    array_add(*components, slang_module);
    for entry_points {
        array_add(*components, it);
    }

    composed_program: *slang.IComponentType;
    slang.ISession_createCompositeComponentType(session, components.data, components.count, *composed_program, *diagnostic_blob);
    if diagnostic_blob then log_diagnostic_blob(diagnostic_blob);
    if !composed_program then return false;

    linked_program: *slang.IComponentType;
    slang.IComponentType_link(composed_program, *linked_program);
    if diagnostic_blob then log_diagnostic_blob(diagnostic_blob);
    if !linked_program then return false;

    spirv_code: *slang.IBlob;
    slang.IComponentType_getEntryPointCode(linked_program, 0, 0, *spirv_code, *diagnostic_blob);
    if diagnostic_blob then log_diagnostic_blob(diagnostic_blob);

    spirv_code_raw: [] u8;
    spirv_code_raw.data = slang.ISlangBlob_getBufferPointer(spirv_code);
    spirv_code_raw.count = xx slang.ISlangBlob_getBufferSize(spirv_code);


    slang.ISlangUnknown_release(spirv_code);
    slang.ISlangUnknown_release(composed_program);
    slang.ISlangUnknown_release(session);

    output_path := tprint("%/%.spv", output_directory, path_strip_extension(filename));

    write_entire_file(output_path, spirv_code_raw.data, spirv_code_raw.count);

    return true;
}

#scope_file

log_diagnostic_blob :: (blob: *slang.IBlob) {
    diagnostic_string := string.{
        data = slang.ISlangBlob_getBufferPointer(blob),
        count = xx slang.ISlangBlob_getBufferSize(blob),
    };
    log("%", diagnostic_string);
}

create_session :: () {
    result := slang.slang_createGlobalSession(slang.SLANG_API_VERSION, *global_session);
    assert(slang.SLANG_SUCCEEDED(result));
    log("Initialized slang shader compiler global session.");
}

global_session: *slang.IGlobalSession;

#import "File";
#import "File_Utilities";
#import "String";

slang :: #import "slang";