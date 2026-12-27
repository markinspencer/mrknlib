#import "Basic";
#import "Process";
#import "System";
mrknlib :: #import "mrknlib";
Level :: mrknlib.TraceLogLevel;

MESSAGE_LEVELS :: Level.[.TRACE, .DEBUG, .INFO, .WARNING, .ERROR, .FATAL];

DEFAULT_OUTPUT :: #string END
INFO: loaded 3 files
WARNING: 100% of "a%b.png"
TRACE: one
DEBUG: two
ERROR: three
unlabelled
INFO: default again
END

Received :: struct {
    level: Level;
    text: string;
}

Point :: struct {
    x, y: s64;
}

received: [..] Received;
points_printed: s64;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

receive :: (level: Level, message: string) {
    array_add(*received, .{level, copy_string(message)});
}

count_point :: (builder: *String_Builder, item: Any, data: *void) -> bool {
    if item.type != type_info(Point) return false;
    points_printed += 1;
    append(builder, "point");
    return true;
}

check_threshold :: (threshold: Level, delivered: s64) {
    mrknlib.set_trace_log_level(threshold);
    received.count = 0;
    for MESSAGE_LEVELS mrknlib.trace_log(it, "message %", it_index);
    require(received.count == delivered, "threshold % delivered % messages, expected %", threshold, received.count, delivered);
    skipped := MESSAGE_LEVELS.count - delivered;
    for received {
        require(it.level == MESSAGE_LEVELS[skipped + it_index], "threshold % delivered % out of order", threshold, it.level);
        require(it.text == tprint("message %", skipped + it_index), "threshold % delivered \"%\"", threshold, it.text);
    }
    print("Threshold % delivered % of 6 messages\n", threshold, delivered);
}

check_child :: (mode: string, exit_code: s32, expected: string) {
    result, output, errors, timed_out := run_command(get_path_of_running_executable(), mode,
        capture_and_return_output = true, timeout_ms = 20000);
    require(!timed_out && result.type == .EXITED, "child % did not finish", mode);
    require(result.exit_code == exit_code, "child % exited %, expected %", mode, result.exit_code, exit_code);
    require(output == expected, "child % wrote \"%\", expected \"%\"", mode, output, expected);
    print("Child % exited %\n", mode, exit_code);
}

write_default_output :: () {
    using mrknlib;
    trace_log(.DEBUG, "hidden by default");
    trace_log(.INFO, "loaded % files", 3);
    trace_log(.WARNING, "%\% of \"%\"", 100, "a%b.png");
    set_trace_log_level(.ALL);
    trace_log(.TRACE, "one");
    trace_log(.DEBUG, "two");
    trace_log(.ERROR, "three");
    trace_log(.ALL, "unlabelled");
    set_trace_log_callback(receive);
    trace_log(.INFO, "sent to the callback");
    set_trace_log_callback(null);
    trace_log(.INFO, "default again");
}

main :: () {
    arguments := get_command_line_arguments();
    if arguments.count > 1 {
        if arguments[1] == {
            case "output"; write_default_output(); return;
            case "fatal";
            case "fatal-callback"; mrknlib.set_trace_log_callback(receive);
            case "fatal-disabled"; mrknlib.set_trace_log_level(.NONE);
            case; exit(2);
        }
        mrknlib.trace_log(.FATAL, "cannot open %", "level.dat");
        print("still running\n");
        return;
    }

    mrknlib.set_trace_log_callback(receive);
    mrknlib.trace_log(.DEBUG, "below the default");
    mrknlib.trace_log(.INFO, "at the default");
    require(received.count == 1 && received[0].text == "at the default", "the default threshold is not INFO");

    check_threshold(.ALL, 6);
    check_threshold(.TRACE, 6);
    check_threshold(.DEBUG, 5);
    check_threshold(.INFO, 4);
    check_threshold(.WARNING, 3);
    check_threshold(.ERROR, 2);
    check_threshold(.FATAL, 1);
    check_threshold(.NONE, 0);

    context.print_style.struct_printer = count_point;
    mrknlib.set_trace_log_level(.WARNING);
    mrknlib.trace_log(.INFO, "at %", Point.{1, 2});
    require(points_printed == 0, "a suppressed message was formatted");
    received.count = 0;
    mrknlib.trace_log(.WARNING, "at %", Point.{1, 2});
    require(points_printed == 1 && received[0].text == "at point", "a delivered message was not formatted once");

    long_text := talloc_string(5000);
    memset(long_text.data, #char "x", long_text.count);
    received.count = 0;
    mrknlib.trace_log(.ERROR, "%!", long_text);
    require(received[0].text == tprint("%!", long_text), "a 5001 byte message was shortened");

    check_child("output", 0, DEFAULT_OUTPUT);
    check_child("fatal", 1, "FATAL: cannot open level.dat\n");
    check_child("fatal-callback", 0, "still running\n");
    check_child("fatal-disabled", 0, "still running\n");
    print("PASS trace messages\n");
}
