
Pipeline :: struct {
    rhi: *RHIPipeline;
    create_callback: Create_Pipeline_Func;
}

Create_Pipeline_Func :: #type (shader: string, bindless_layout: *RHIDescriptorSetLayout, constant_layout: *RHIDescriptorSetLayout) -> *RHIPipeline;

shader_source_dir :: "assets/shaders/source";
shader_compiled_dir :: "assets/shaders/compiled";

known_pipelines: Table(string, Pipeline);
shader_file_watcher: File_Watcher(void);

shader_watcher_init :: () {
    push_allocator(arena_allocator(persistent_arena));

    if !init(*shader_file_watcher, shader_file_change_callback, null, events_to_watch = .ALL_EVENTS) {
        log_error("Failed to register shader file watcher. Shader hot reloading is disabled.");
        return;
    }

    if !add_directories(*shader_file_watcher, shader_source_dir) {
        log_error("Failed to add shader source dir to file watcher. Shader hot reloading is disabled.");
        return;
    }

    remember_allocators(*known_pipelines);
}

check_shader_hotreloading :: () {
    if recompile_all_shaders {
        for * known_pipelines {
            compile_pipeline(it, it_index, force = true);
        }
        log("All shaders recompiled.");
        recompile_all_shaders = false;
    }
    process_changes(*shader_file_watcher);
}

register_pipeline :: (source_file: string, func: Create_Pipeline_Func) {
    if !shader_file_watcher.callback then return;

    pipeline: Pipeline;
    pipeline.create_callback = func;
    compile_pipeline(*pipeline, source_file);

    table_add(*known_pipelines, path_filename(source_file), pipeline);
}

RecompileAllShaders :: (world: *World, key_state: Key_Current_State) {
    if test_flag_bit(key_state, .START) {
        recompile_all_shaders = true;
        log("Recompiling all shaders...");
    }
} @RegisterInputAction

#scope_file

shader_file_change_callback :: (watcher: *File_Watcher(void), change: *File_Change, user_data: *void) {
    if test_flag_bit(change.events, .MODIFIED) {
        file := path_strip_extension(path_filename(change.full_path));

        log("Shader file modified. Recompiling %...", file);

        pipeline := table_find_pointer(*known_pipelines, file);

        if pipeline {
            rhi_device_wait_idle();

            if pipeline.rhi.type == RHIComputePipeline {
                rhi := cast(*RHIComputePipeline) pipeline.rhi;
                rhi_compute_pipeline_destroy(rhi);
                rhi.* = .{};
            } else {
                rhi := cast(*RHIGraphicsPipeline) pipeline.rhi;
                rhi_graphics_pipeline_destroy(rhi);
                rhi.* = .{};
            }

            compile_pipeline(pipeline, file);
        }
    }
}

compile_pipeline :: (pipeline: *Pipeline, file: string, force: bool = false) {
    source_file := tprint("%/%.slang", shader_source_dir, file);
    compiled_file := tprint("%/%.spv", shader_compiled_dir, file);

    source_modtime, _ := file_modtime_and_size(source_file);
    compiled_modtime, _ := file_modtime_and_size(compiled_file);

    // only recompile the shader itself if the source is newer than the compiled data.
    if OS != .LINUX {
        if force || compare_apollo_times(source_modtime, compiled_modtime) > 0 {
            success := compile_shader(shader_compiler, tprint("%/%.slang", shader_source_dir, file), shader_compiled_dir, false,, arena_allocator(scratch_arena));
            assert(success, "Failed to compile shader %", file);
        }
    }
    pipeline.rhi = pipeline.create_callback(file, *g_view_registry.descriptor_set_layout, *offset_buffer_descriptor_set_layout);
}

recompile_all_shaders: bool;

#import "File_Watcher";
#load "shader_compilation.jai";

#if OS == .WINDOWS {
    shader_compiler := "utils/win/slang/slangc.exe";
} else #if OS == .LINUX {
    shader_compiler := "utils/linux/slang/slangc";
} else #if OS == .MACOS {
    shader_compiler := "slangc";
} else {
    #assert false, "Vulkan shader compilation is not supported in this platform";
}
