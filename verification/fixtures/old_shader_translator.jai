#program_export
spvc_get_version :: (major: *u32, minor: *u32, patch: *u32) #c_call {
    major.* = 0;
    minor.* = 30;
    patch.* = 0;
}
