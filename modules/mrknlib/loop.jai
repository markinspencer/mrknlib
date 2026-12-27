LoopFrameStatus :: enum {
    FAILED;
    CLOSED;
    SKIPPED;
    PRESENTED;
}

draw_frame :: (background: Color, body: Code) -> LoopFrameStatus, string #expand {
    conflict := loop_frame_conflict();
    if conflict return .FAILED, conflict;
    poll_input_events();
    if window_should_close() return .CLOSED, "";

    owner, error := begin_frame(background);
    if error return .FAILED, error;
    if owner.status == .READY {
        defer cancel_frame(owner);
        #insert body;
        ok, diagnostic, presented := end_frame(owner);
        graphics.report_frame(diagnostic, presented);
        if !ok return .FAILED, diagnostic;
        if presented return .PRESENTED, "";
    }

    if platform.window.reader == .LIBRARY sleep_milliseconds(16);
    return .SKIPPED, "";
}

#scope_file

#import "Basic";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
platform :: #import "mrknlib/platform";

loop_frame_conflict :: () -> string {
    if platform.window.handle == null return platform.NO_WINDOW;
    if platform.window.reader == .HOST_IDLE return "Complete an sdl_events poll before calling draw_frame().";
    if platform.window.reader == .HOST_POLL return "Call sdl_events.end_poll() before calling draw_frame().";
    if graphics.frame.active && graphics.frame.stage != .PREPARING return "End or cancel the current frame before calling draw_frame().";
    return "";
}
