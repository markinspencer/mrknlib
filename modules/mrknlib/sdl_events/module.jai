#module_parameters(BUTTON_STATE: Type);

begin_poll :: () -> bool {
    if platform.window.reader != .HOST_IDLE && platform.window.reader != .HOST_READY return false;

    platform.clear_input_edges();
    platform.window.reader = .HOST_POLL;
    return true;
}

forward_event :: (event: *SDL_Event) -> bool {
    if platform.window.reader != .HOST_POLL || event == null return false;

    platform.apply_event(event);
    return true;
}

end_poll :: () -> bool {
    if platform.window.reader != .HOST_POLL return false;

    platform.window.reader = .HOST_READY;
    return true;
}

#scope_file

#import "Extensions/SDL3";

platform :: #import "mrknlib/platform"(BUTTON_STATE);
