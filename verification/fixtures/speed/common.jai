#import "Basic";
File :: #import "File";
Win :: #import "Windows";

option :: (name: string) -> bool {
    Compiler :: #import "Compiler";
    for Compiler.get_build_options().compile_time_command_line if it == name return true;
    return false;
}

RAY :: #run option("raylib");
frequency: s64;

require :: inline (ok: bool, message: string) {
    if !ok {
        print("FAIL %\n", message);
        exit(1);
    }
}

ticks :: () -> s64 {
    value: s64;
    Win.QueryPerformanceCounter(*value);
    return value;
}
