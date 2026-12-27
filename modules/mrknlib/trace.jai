Trace_Level :: enum {
    ALL;
    TRACE;
    DEBUG;
    INFO;
    WARNING;
    ERROR;
    FATAL;
    NONE;
}

Trace_Callback :: #type (level: Trace_Level, message: string);

set_trace_level :: (level: Trace_Level) {
    lowest_level = level;
}

set_trace_callback :: (callback: Trace_Callback) {
    deliver = callback;
}

trace_log :: (level: Trace_Level, format: string, args: ..Any) {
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

lowest_level := Trace_Level.INFO;
deliver: Trace_Callback;
