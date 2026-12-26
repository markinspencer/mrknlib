Settled :: struct {
    window: s64;
}

settle :: (_title: string, primer: Scene, background: u8) -> Settled {
    scene_frame(primer, background, serialized = true);
    return .{};
}

uncovered :: (_window: s64) -> bool {
    return true;
}

write_settled :: (settled: Settled) {
}

in_ticks :: (milliseconds: float64) -> s64 {
    return cast(s64) (milliseconds * TICKS_PER_MS);
}

spin_until :: (due: s64) {
    clock = max(clock, due);
}
