#import "Basic";
#import "Compiler";
#import "File";
#import "String";

#run {
    options := get_build_options();
    options.output_executable_name = "main";
    set_build_options_dc(.{do_output = false});
    program := compiler_create_workspace("program");
    set_build_options(options, program);
    compiler_begin_intercept(program);
    add_build_file(tprint("%/package_without_window.jai", #filepath), program);
    while true {
        message := compiler_wait_for_message();
        if message.kind == .COMPLETE break;
        if message.kind == .PHASE change_program(cast(*Message_Phase) message);
    }
    compiler_end_intercept(program);
}

change_program :: (phase: *Message_Phase) {
    if phase.phase != .POST_WRITE_EXECUTABLE return;
    bytes, success := read_entire_file(phase.executable_name);
    assert(success);
    assert(write_entire_file(phase.executable_name, join(bytes, "changed by the build code")));
}

main :: () {}
