Loop_Frame_Status :: enum {
    FAILED;
    CLOSED;
    SKIPPED;
    PRESENTED;
}

draw_frame :: (background: Color, body: Code) -> Loop_Frame_Status, string #expand {
    conflict := loop_frame_conflict();
    if conflict return .FAILED, conflict;
    poll_events();
    if window_should_close() return .CLOSED, "";

    owner, error := begin_frame(background);
    if error return .FAILED, error;
    if owner.status == .READY {
        defer cancel_frame(owner);
        #insert body;
        presented, diagnostic := end_frame(owner);
        if diagnostic return .FAILED, diagnostic;
        if presented return .PRESENTED, "";
    }

    sleep_milliseconds(16);
    return .SKIPPED, "";
}

#scope_file

#import "Basic";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
platform :: #import "mrknlib/platform"(Button_State);

loop_frame_conflict :: () -> string {
    if platform.window.handle == null return "Open a window before calling draw_frame().";
    if platform.window.reader != .LIBRARY return "Use explicit frames with host-managed SDL events.";
    if graphics.frame.active return "End or cancel the current frame before calling draw_frame().";
    return "";
}
