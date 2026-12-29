#scope_module

join_blocks :: (before: *float32, before_quarter: s64, now: *float32, quarter: s64,
                window: *float32, joined: *float32) {
    shorter := min(before_quarter, quarter);
    alone_before := before_quarter - shorter;
    alone_now := quarter - shorter;
    memcpy(joined, before, alone_before * size_of(float32));
    overlap(before + alone_before, now + alone_now, window, shorter, joined + alone_before);
    rest := joined + before_quarter + shorter;
    for 0..alone_now - 1 rest[it] = -now[alone_now - 1 - it];
}

write_samples :: (line: *float32, count: s64, samples: *s16, channels: s64) {
    LOWEST :: -1.0;
    HIGHEST: float32 : 32767.0 / 32768.0;
    LAST_BIT_IS_A_STEP: float32 : 384.0;
    for 0..count - 1 {
        shifted := min(max(line[it], LOWEST), HIGHEST) + LAST_BIT_IS_A_STEP;
        samples[it * channels] = cast,trunc(s16) (cast(*u32) *shifted).*;
    }
}

#scope_file

overlap :: (before: *float32, now: *float32, window: *float32, quarter: s64, joined: *float32) {
    for 0..quarter - 1 {
        mirrored := 2 * quarter - 1 - it;
        rising, falling := window[it], window[mirrored];
        joined[it] = now[it] * rising + before[it] * falling;
        joined[mirrored] = before[it] * rising - now[it] * falling;
    }
}

#import "Basic";
