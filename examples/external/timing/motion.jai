Motion :: struct {
    x: float64 = 20;
}

advance_motion :: (motion: *Motion, width: s32) {
    span := cast(float64) width - 40;
    if span <= 0 {
        motion.x = max(0, cast(float64) width / 2 - 6);
        return;
    }
    offset := max(0, motion.x - 20) + 100 * m.frame_time();
    motion.x = 20 + offset - Math.floor(offset / span) * span;
}

draw_motion :: (texture: m.Texture, motion: Motion) -> bool, string {
    ok, error := m.draw_sprite(texture, .{xx motion.x, 75}, scale = .{12, 12});
    if !ok return false, error;
    return m.draw_default_text(tprint("% FPS", m.fps()), .{16, 16}, scale = 2, tint = m.RAYWHITE);
}

#scope_file

Math :: #import "Math";
