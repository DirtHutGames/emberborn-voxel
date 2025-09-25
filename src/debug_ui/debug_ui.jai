show_stats :: true;

render_debug_ui :: (world: *World) {
    if show_stats {
        render_stats_overlay();
    }
}

render_stats_overlay :: () {
    viewport := ImGui.GetMainViewport();
    PADDING :: 10.;

    ImGui.SetNextWindowPos(viewport.WorkPos + .{PADDING, PADDING});

    ImGui.SetNextWindowBgAlpha(0.35);
    if ImGui.Begin("Stats", null, .NoMove | .NoDecoration | .AlwaysAutoResize | .NoSavedSettings | .NoFocusOnAppearing | .NoNav) {
        ImGui.TextUnformatted("Stats");
        ImGui.Separator();
        ImGui.Text("Render FPS: % (% ms)",  cast(u32)(1. / g_time.delta_time), formatFloat(g_time.delta_time * 1000, trailing_width = 2));


        ImGui.NewLine();
        ImGui.Text("Networking Stats");
        ImGui.Separator();
        ImGui.Text("Server tick rate: % TPS",  g_time.FIXED_TICK_RATE);
        ImGui.Text("Ping: % ms", formatFloat(g_client.average_rtt * 500., trailing_width = 2));
    }
    ImGui.End();
}
