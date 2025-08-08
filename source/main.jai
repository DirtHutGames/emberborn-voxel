// #todo: move the following structs out of this file:


main :: () {
    // set the working directory to be the root of the project folder which is always 2 directories up from the binary itself.
    working_dir := (tprint("%/../..", path_strip_filename(get_path_of_running_executable())));
    set_working_directory(working_dir);

    log_init();

    window_system_init();
    imgui_init();
    rendering_init();

    event_loop();
}

event_loop :: () {
    last_time := seconds_since_init();

    while true {
        defer g_time.current_tick += 1;

        now := seconds_since_init();
        g_time.delta_time = cast(float) (now - last_time);
        last_time = now;

        hal_input_update();
        window_system_update();


        if g_should_exit {
            break;
        }

        rendering_begin_frame();
        ImGui.NewFrame();

        expected_tick := get_fixed_ticks_from_time(xx seconds_since_init());
        while g_time.current_fixed_tick < expected_tick {
            defer g_time.current_fixed_tick += 1;

            fixed_tick();
        }

        tick();


        rendering_end_frame();

        reset_temporary_storage();
    }
}

fixed_tick :: () {

}

tick :: () {
    cam: Camera;
    pos: Position;
    ImGui.ShowDemoWindow();
    render_scene(cam.projection, pos);
}

g_should_exit: bool;

#load "utils.jai";
#load "byte_buffer.jai";

#load "logging.jai";
#load "time.jai";
#load "entity_data.jai";
#load "entity.jai";

#load "networking.jai";

#load "assets.jai";

#load "hal/hal_input.jai";
#load "hal/hal_window.jai";
#load "rendering/rendering.jai";
#load "imgui.jai";

#import "Basic";
#import "Hash_Table";
#import "String";
#import "System";
#import "raddbg_markup";
