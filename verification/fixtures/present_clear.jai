present_clear :: (color: library.Color) -> bool, string {
    owner, error := library.begin_frame(color);
    if owner.status != .READY return false, error;
    _, present_error, presented := library.end_frame(owner);
    return presented, present_error;
}

#scope_file

library :: #import "mrknlib";
