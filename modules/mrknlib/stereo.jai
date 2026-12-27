VrDeviceInfo :: struct {
    h_resolution: s32;
    v_resolution: s32;
    h_screen_size: float32;
    v_screen_size: float32;
    eye_to_screen_distance: float32;
    lens_separation_distance: float32;
    interpupillary_distance: float32;
    lens_distortion_values: [4] float32;
    chroma_ab_correction: [4] float32;
}

VrStereoConfig :: struct {
    projection: [2] Matrix;
    view_offset: [2] Matrix;
    left_lens_center: [2] float32;
    right_lens_center: [2] float32;
    left_screen_center: [2] float32;
    right_screen_center: [2] float32;
    scale: [2] float32;
    scale_in: [2] float32;
}

load_vr_stereo_config :: (device: VrDeviceInfo) -> VrStereoConfig, string {
    return .{}, "load_vr_stereo_config() is not ready yet.";
}

unload_vr_stereo_config :: (config: VrStereoConfig) -> bool, string {
    return false, "unload_vr_stereo_config() is not ready yet.";
}

begin_vr_stereo_mode :: (config: VrStereoConfig) -> bool, string {
    return false, "begin_vr_stereo_mode() is not ready yet.";
}

end_vr_stereo_mode :: () -> bool, string {
    return false, "end_vr_stereo_mode() is not ready yet.";
}
