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

#add_context delivering_message: bool;

lowest_level := TraceLogLevel.INFO;
deliver: TraceLogCallback;

trace_log :: (level: TraceLogLevel, format: string, args: ..Any) {
    if level < lowest_level return;

    message := sprint(format, ..args);
    defer free(message);
    if deliver {
        during_delivery := context;
        during_delivery.delivering_message = true;
        push_context during_delivery { deliver(level, message); }
        return;
    }

    if level == .ALL || level == .NONE print("%\n", message);
    else print("%: %\n", level, message);
    if level == .FATAL exit(1);
}

warn :: (format: string, args: ..Any) {
    if !context.delivering_message trace_log(.WARNING, format, ..args);
}

report_error :: (format: string, args: ..Any) {
    if deliver warn(format, ..args);
    else if lowest_level <= .WARNING log_error(format, ..args);
}

#scope_file

#import "Basic";
