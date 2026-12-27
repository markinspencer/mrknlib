TraceLogLevel :: logging.TraceLogLevel;
TraceLogCallback :: logging.TraceLogCallback;

set_trace_log_level :: (level: TraceLogLevel) {
    logging.lowest_level = level;
}

set_trace_log_callback :: (callback: TraceLogCallback) {
    logging.deliver = callback;
}

trace_log :: (level: TraceLogLevel, format: string, args: ..Any) {
    logging.trace_log(level, format, ..args);
}

#scope_module

reported :: (error: string) -> string {
    if error logging.report_error("%", error);
    return error;
}

logging :: #import "mrknlib/logging";
