Frame_Clock :: struct {
    period_ns: u64;
    ready_ns: u64;
    has_ready: bool;
    delta_ns: u64;
    presentations: [11] u64;
    next_presentation: s64;
    presentation_count: s64;
}

now_ns :: SDL_GetTicksNS;

seconds :: (ns: u64) -> float64 {
    return cast(float64) ns / NANOS_PER_SECOND;
}

limit :: (clock: *Frame_Clock, fps: s64) {
    clock.period_ns = ifx fps > 0 then (NANOS_PER_SECOND - 1) / cast(u64) fps + 1 else 0;
}

record_ready :: (clock: *Frame_Clock) {
    now := now_ns();
    if clock.has_ready clock.delta_ns = now - clock.ready_ns;
    clock.ready_ns = now;
    clock.has_ready = true;
}

record_presentation :: (clock: *Frame_Clock) {
    wait_for_limit(clock);
    count_presentation(clock, now_ns());
}

record_drawing :: (clock: *Frame_Clock, presented: bool) {
    wait_for_limit(clock, ifx presented then 0 else SKIPPED_FRAME_NS);
    now := now_ns();
    clock.delta_ns = now - clock.ready_ns;
    clock.ready_ns = now;
    clock.has_ready = true;
    if presented count_presentation(clock, now);
}

skip_pause :: (clock: *Frame_Clock) {
    now := now_ns();
    for *clock.presentations it.* += now - clock.ready_ns;
    clock.ready_ns = now;
}

presentation_rate :: (clock: *Frame_Clock) -> s32 {
    if clock.presentation_count < 2 return 0;
    slots := clock.presentations.count;
    latest := (clock.next_presentation + slots - 1) % slots;
    oldest := ifx clock.presentation_count == slots then clock.next_presentation else 0;
    span := clock.presentations[latest] - clock.presentations[oldest];
    if !span return 0;
    intervals := cast(u64) (clock.presentation_count - 1);
    rounded := (intervals * NANOS_PER_SECOND + span / 2) / span;
    return cast(s32) min(rounded, cast(u64) 0x7fffffff);
}

rest :: (ns: u64) {
    if ns > SHORTEST_EXACT_SLEEP_NS {
        SDL_DelayPrecise(ns);
        return;
    }
    end := now_ns() + ns;
    while now_ns() < end {}
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

NANOS_PER_SECOND :: cast(u64) 1000000000;
SKIPPED_FRAME_NS :: cast(u64) 16000000;
SHORTEST_EXACT_SLEEP_NS :: cast(u64) 2000000;

wait_for_limit :: (clock: *Frame_Clock, least_ns: u64 = 0) {
    period := max(clock.period_ns, least_ns);
    used := now_ns() - clock.ready_ns;
    if used < period rest(period - used);
}

count_presentation :: (clock: *Frame_Clock, now: u64) {
    clock.presentations[clock.next_presentation] = now;
    clock.next_presentation = (clock.next_presentation + 1) % clock.presentations.count;
    if clock.presentation_count < clock.presentations.count clock.presentation_count += 1;
}
