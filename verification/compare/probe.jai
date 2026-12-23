Bench_Win :: #import "Windows";

Bench_API_Clocks :: struct {
    open_enter, open_exit, view_enter, view_exit, present_enter, present_exit: s64;
}

Bench_Frame :: struct {
    api: Bench_API_Clocks;
    camera: [12] float32;
    slot, blocked, acquire, submit, present: s64;
    draws, instances, indices: s64;
    signature: u64 = 14695981039346656037;
}

Bench_State :: struct {
    frame: Bench_Frame;
    submitted, completed, drains, uploads, upload_bytes: s64;
    unpaced, trace_draws: bool;
    presentation: string;
    buffers: s64;
}

bench: Bench_State;

bench_ticks :: () -> s64 {
    value: s64;
    Bench_Win.QueryPerformanceCounter(*value);
    return value;
}

bench_indexed :: inline (index_count: s64, instance_count: s64) {
    using bench.frame;
    draws += 1;
    instances += instance_count;
    indices += index_count * instance_count;
    if bench.trace_draws {
        signature = (signature ^ cast(u64) index_count) * 1099511628211;
        signature = (signature ^ cast(u64) instance_count) * 1099511628211;
    }
}
