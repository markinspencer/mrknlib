TraceLogLevel :: enum {
    ALL;
    TRACE;
    DEBUG;
    INFO;
    WARNING;
    ERROR;
    FATAL;
    NONE;
}

TraceLogCallback :: #type (level: TraceLogLevel, message: string);

set_trace_log_level :: (level: TraceLogLevel) {
    lowest_level = level;
}

set_trace_log_callback :: (callback: TraceLogCallback) {
    deliver = callback;
}

trace_log :: (level: TraceLogLevel, format: string, args: ..Any) {
    if level < lowest_level return;

    message := sprint(format, ..args);
    defer free(message);
    if deliver {
        deliver(level, message);
        return;
    }

    if level == .ALL || level == .NONE print("%\n", message);
    else print("%: %\n", level, message);
    if level == .FATAL exit(1);
}

#scope_file

#import "Basic";

lowest_level := TraceLogLevel.INFO;
deliver: TraceLogCallback;
