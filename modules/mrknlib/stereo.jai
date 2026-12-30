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
    using device;
    if h_resolution <= 0 || v_resolution <= 0 return .{}, "The resolution of a VrDeviceInfo must be positive.";
    if !(h_screen_size > 0 && v_screen_size > 0 && eye_to_screen_distance > 0) {
        return .{}, "The screen size of a VrDeviceInfo and the distance to the screen must be positive.";
    }
    aspect := h_resolution * cast(float32) 0.5 / v_resolution;
    lens_shift := (h_screen_size * 0.25 - lens_separation_distance * 0.5) / h_screen_size;
    distortion := distortion_at(Math.abs(-1 - 4 * lens_shift), lens_distortion_values);
    fov_y := 2 * Math.atan2(v_screen_size * 0.5 * distortion, eye_to_screen_distance);
    projection, exists := matrix_perspective(fov_y, aspect, frame.clip_planes.near, frame.clip_planes.far);

    shift_on_screen := 4 * lens_shift;
    half_eye_distance := interpupillary_distance * 0.5;
    config := VrStereoConfig.{
        projection = .[matrix_multiply(projection, matrix_translate(shift_on_screen, 0, 0)),
                       matrix_multiply(projection, matrix_translate(-shift_on_screen, 0, 0))],
        view_offset = .[matrix_translate(half_eye_distance, EYES_ABOVE_NECK, EYES_BEFORE_NECK),
                        matrix_translate(-half_eye_distance, EYES_ABOVE_NECK, EYES_BEFORE_NECK)],
        left_lens_center = .[0.25 + lens_shift, 0.5],
        right_lens_center = .[0.75 - lens_shift, 0.5],
        left_screen_center = .[0.25, 0.5],
        right_screen_center = .[0.75, 0.5],
        scale = .[0.25 / distortion, 0.5 * aspect / distortion],
        scale_in = .[4, 2 / aspect]
    };
    if !exists || !is_finite(config) return .{}, "The numbers of this VrDeviceInfo describe no headset.";
    return config, "";
}

unload_vr_stereo_config :: (config: VrStereoConfig) -> bool, string {
    return true, "";
}

begin_vr_stereo_mode :: (config: VrStereoConfig) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_vr_stereo_mode().";
    if frame.view.active return false, "Call end_mode_3d() before begin_vr_stereo_mode().";
    if stereo_is_active() return false, "Call end_vr_stereo_mode() before starting it again.";
    for 0..1 if !shows_a_picture(config.view_offset[it], config.projection[it]) {
        return false, "Provide a config from load_vr_stereo_config() to begin_vr_stereo_mode().";
    }
    frame.modes |= .BOTH_EYES;
    for * seen_by_eyes().* {
        it.* = eye_view(config.view_offset[it_index], config.projection[it_index]);
        if !looks_straight_ahead(it.*) frame.modes |= .TURNED_EYES;
    }
    frame.prepared = .{};
    start_recording();
    return true, "";
}

end_vr_stereo_mode :: () -> bool, string {
    if !stereo_is_active() return false, "Call begin_vr_stereo_mode() before end_vr_stereo_mode().";
    if frame.view.active return false, "Call end_mode_3d() before end_vr_stereo_mode().";
    show_to_both_eyes();
    close_batch();
    frame.modes &= ~(.BOTH_EYES | .TURNED_EYES);
    frame.prepared = .{};
    return true, "";
}

#scope_file

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

EYES_ABOVE_NECK :: 0.075;
EYES_BEFORE_NECK :: 0.045;

distortion_at :: (radius: float32, values: [4] float32) -> float32 {
    squared := radius * radius;
    return values[0] + values[1] * squared + values[2] * squared * squared + values[3] * squared * squared * squared;
}

is_finite :: (config: VrStereoConfig) -> bool {
    numbers: [] float32 = .{size_of(VrStereoConfig) / size_of(float32), xx *config};
    for numbers if !Math.is_finite(it) return false;
    return true;
}

shows_a_picture :: (view_offset: Matrix, projection: Matrix) -> bool {
    whole := matrix_multiply(view_offset, projection);
    for whole.floats if !Math.is_finite(it) return false;
    _, exists := matrix_invert(whole);
    return exists;
}
