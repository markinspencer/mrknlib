wait_time :: (seconds: float64) {
    if !(seconds > 0) return;
    timing.rest(cast(u64) min(seconds * NANOS_PER_SECOND, LONGEST_WAIT_NS));
}

#scope_file

#import "Basic";
timing :: #import "mrknlib/timing";

NANOS_PER_SECOND :: 1.0e9;
LONGEST_WAIT_NS :: 9.0e18;
