now: u64 = 1000000000;
presentation_delay: u64;
fail_presentation: bool;

ticks :: () -> u64 {
    return now;
}

advance_ms :: (milliseconds: u64) {
    now += milliseconds * 1000000;
}

delay :: (ns: u64) {
    now += ns;
}
