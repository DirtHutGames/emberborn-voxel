show_stats :: true;

render_debug_ui :: (world: *World) {
    if show_stats {
        render_stats_overlay();
    }
}

ResetTAAHistory :: (world: *World, key_state: Key_Current_State) {
    g_gbuffer.needs_clear = true;
} @RegisterInputAction

render_stats_overlay :: () {
    viewport := ImGui.GetMainViewport();
    PADDING :: 10.;

    ImGui.SetNextWindowPos(viewport.WorkPos + .{PADDING, PADDING});

    ImGui.SetNextWindowBgAlpha(0.35);
    if ImGui.Begin("Stats", null, .NoMove | .NoDecoration | .AlwaysAutoResize | .NoSavedSettings | .NoFocusOnAppearing | .NoNav) {
        ImGui.PushFont(medium_font);
        ImGui.TextUnformatted("Stats");
        ImGui.PopFont();
        ImGui.Separator();
        ImGui.Text("Render FPS: % (% ms)",  cast(u32)(1. / g_time.delta_time), formatFloat(g_time.delta_time * 1000, trailing_width = 2));


        ImGui.NewLine();
        ImGui.PushFont(medium_font);
        ImGui.Text("Networking");
        ImGui.PopFont();
        ImGui.Separator();
        ImGui.Text("Server tick rate: % TPS",  g_time.FIXED_TICK_RATE);
        ImGui.Text("Ping: % ms", formatFloat(g_client.average_rtt * 500., trailing_width = 2));

        ImGui.NewLine();
        ImGui.PushFont(medium_font);
        ImGui.Text("Memory Arenas");
        ImGui.Separator();
        ImGui.PopFont();
        for arena : (*Arena).[global_arena, persistent_arena, frame_arena(), rdg_frame_arena(*g_render_graph)] {
            ImGui.Text("%: % kb", arena.debug_name, formatFloat(arena.pos / 1024., trailing_width = 3));
        }

        #if LOW_LEVEL_MEMORY_TRACKING {
            high_watermark: float = 0.;
            for arena : all_arenas {
                high_watermark += arena.pos;
            }
            ImGui.Text("Total: % mb", formatFloat(high_watermark / (1024. * 1024.), trailing_width = 3));
        }
    }
    ImGui.End();


    if ImGui.Begin("Build", null) {
        volumes: [..] *Voxel_Volume;
        volumes.allocator = arena_allocator(scratch_arena);
        volume_entity_names: [..] *u8;
        volume_entity_names.allocator = arena_allocator(scratch_arena);

        for each_entity_with(*g_world, Voxel_Volume) {
            array_add(*volume_entity_names, temp_c_string(it._entity.name));
            array_add(*volumes, it._Voxel_Volume);
        }

        if ImGui.Combo("Voxel Volumes", *current_volume_index, volume_entity_names.data, xx volume_entity_names.count) {
        }

        current_volume := ifx current_volume_index < volume_entity_names.count then volumes[current_volume_index] else null;

        if current_volume {
            val: s32 = current_material;
            if ImGui.InputInt("Material ID", *val) {
                current_material = xx,trunc val;
            }
            col: [3] float;
            col[0] = current_volume.palette[current_material].color[0].(float) / 255.;
            col[1] = current_volume.palette[current_material].color[1].(float) / 255.;
            col[2] = current_volume.palette[current_material].color[2].(float) / 255.;
            if ImGui.ColorEdit3("color", *col) {
                current_volume.palette[current_material].color[0] = (col[0] * 255.).(u8);
                current_volume.palette[current_material].color[1] = (col[1] * 255.).(u8);
                current_volume.palette[current_material].color[2] = (col[2] * 255.).(u8);
            }

            if ImGui.SliderFloat("Emissive", *current_volume.palette[current_material].emission, 0., 200.) {
            }

            ImGui.InputInt("brush size", *brush_size);
        }
    
    }
    ImGui.End();

}

brush_size: s32;
current_material: u8;
current_volume_index: s32;