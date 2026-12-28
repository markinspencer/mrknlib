#import "Basic";
#import "Process";
#import "System";
math :: #import "Math";
mrknlib :: #import "mrknlib";

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

now_ns :: () -> s64 {
    return to_nanoseconds(current_time_monotonic());
}

check_wait :: (seconds: float64, least_ns: s64) {
    before := now_ns();
    mrknlib.wait_time(seconds);
    waited := now_ns() - before;
    require(waited >= least_ns, "% seconds returned after % ns", seconds, waited);
    print("Waited at least % ns\n", least_ns);
}

check_short_waits :: () {
    asked_ns, shortest := 200_000, math.S64_MAX;
    for 1..100 {
        before := now_ns();
        mrknlib.wait_time(0.0002);
        waited := now_ns() - before;
        require(waited >= asked_ns, "0.0002 seconds returned after % ns", waited);
        shortest = min(shortest, waited);
    }
    require(shortest < asked_ns + 50_000, "the shortest of 100 waits of 0.0002 seconds took % ns", shortest);
    print("Waited 0.0002 seconds with less than 0.00005 seconds more\n");
}

child_finishes :: (mode: string, timeout_ms: int) -> bool {
    result, output, errors, timed_out := run_command(get_path_of_running_executable(), mode,
        capture_and_return_output = true, timeout_ms = timeout_ms);
    if timed_out return false;
    require(result.type == .EXITED && result.exit_code == 0, "child % failed", mode);
    return true;
}

main :: () {
    arguments := get_command_line_arguments();
    if arguments.count > 1 {
        if arguments[1] == {
            case "zero"; mrknlib.wait_time(0);
            case "negative"; mrknlib.wait_time(-3600);
            case "nan"; mrknlib.wait_time(math.FLOAT64_NAN);
            case "negative infinity"; mrknlib.wait_time(-math.FLOAT64_INFINITY);
            case "infinity"; mrknlib.wait_time(math.FLOAT64_INFINITY);
            case; exit(1);
        }
        return;
    }

    check_short_waits();
    check_wait(0.0125, 12_500_000);
    check_wait(0.25, 250_000_000);
    check_wait(1.1, 1_100_000_000);
    for string.["zero", "negative", "nan", "negative infinity"] {
        require(child_finishes(it, 20000), "a % wait did not return", it);
        print("A % wait returned\n", it);
    }
    require(!child_finishes("infinity", 1500), "an infinite wait returned");
    print("PASS waiting\n");
}
