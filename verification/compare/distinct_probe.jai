Bench_Detail :: struct {
    validate_start, validate_end, record_start, record_end: s64;
    mesh_count: s64;
    meshes: [1000] u64;
}

bench_detail: Bench_Detail;

bench_distinct_enabled :: () -> bool {
    Compiler :: #import "Compiler";
    for arg: Compiler.get_build_options().compile_time_command_line {
        if arg == "compare_distinct" return true;
    }
    return false;
}

BENCH_DISTINCT :: #run bench_distinct_enabled();

bench_mesh :: inline (id: u64) {
    if bench.trace_draws && bench_detail.mesh_count < bench_detail.meshes.count {
        bench_detail.meshes[bench_detail.mesh_count] = id;
        bench_detail.mesh_count += 1;
    }
}
