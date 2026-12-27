#import "Basic";
#import "Process";
#import "String";
#import "System";
Environment :: #import "Windows";
mrknlib :: #import "mrknlib";
render_state :: #import "mrknlib/render_state"(mrknlib.Color, mrknlib.Texture2D, mrknlib.FrameStats);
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

ABSENT_FONT :: "absent.bdf";
IN_NO_FOLDER :: "absent folder/written.txt";
VULKAN :: !render_state.D3D12;
CORNERS :: float32.[0, 0, 0, 1, 0, 0, 0, 1, 0];
NO_NUMBERS :: float32.[0, 0, 0, 1, 0, 0, 0, 0h7f80_0000, 0];
GRAY :: u8.[128];
SHADER_WITH_AN_ERROR :: "#version 330\nvoid main() { unknown = 1; }\n";

TILE_MODEL :: #string END
mtllib tile.mtl
v 0 0 0
v 1 0 0
v 0 1 0
vt 0 0
usemtl tile
f 1/1 2/1 3/1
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
tile_picture: string;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

receive :: (level: Level, message: string) {
    array_add(*received, .{level, copy_string(message)});
}

receive_and_fail :: (level: Level, message: string) {
    receive(level, message);
    mrknlib.load_file_text("absent log.txt");
}

receive_and_load_tile :: (level: Level, message: string) {
    receive(level, message);
    mrknlib.unload_model(mrknlib.load_model("tile.obj"));
}

not_an_image :: () -> string {
    return get_path_of_running_executable();
}

gray_image :: () -> mrknlib.Image {
    return .{data = GRAY, width = 1, height = 1, format = .UNCOMPRESSED_GRAYSCALE};
}

mesh_with :: (corners: [] float32) -> mrknlib.Mesh {
    return .{vertices = corners, vertex_count = 3, triangle_count = 1};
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

Failing_Call :: struct {
    name: string;
    run: () -> error: string;
}

FAILING_CALLS :: Failing_Call.[
    .{"init_window", () -> string { _, error := mrknlib.init_window(-1, 100, "Too narrow"); return error; }},
    .{"init_audio_device", () -> string { _, error := mrknlib.init_audio_device(); return error; }},
    .{"load_font", () -> string { _, error := mrknlib.load_font(ABSENT_FONT); return error; }},
    .{"load_sound", () -> string { _, error := mrknlib.load_sound("absent.wav"); return error; }},
    .{"load_sound_alias", () -> string { _, error := mrknlib.load_sound_alias(.{}); return error; }},
    .{"load_texture", () -> string { _, error := mrknlib.load_texture("absent.png"); return error; }},
    .{"load_texture_from_image", () -> string { _, error := mrknlib.load_texture_from_image(.{}); return error; }},
    .{"load_image_from_texture", () -> string { _, error := mrknlib.load_image_from_texture(.{}); return error; }},
    .{"load_render_texture", () -> string { _, error := mrknlib.load_render_texture(20, 20); return error; }},
    .{"resize_render_texture", () -> string { _, error := mrknlib.resize_render_texture(.{}, 20, 20); return error; }},
    .{"load_image_from_screen", () -> string { _, error := mrknlib.load_image_from_screen(); return error; }},
    .{"take_screenshot", () -> string { _, error := mrknlib.take_screenshot("absent.png"); return error; }},
    .{"load_model", () -> string { _, error := mrknlib.load_model("absent.obj"); return error; }},
    .{"load_model_animations", () -> string { _, error := mrknlib.load_model_animations("absent.obj"); return error; }},
    .{"load_materials", () -> string { _, error := mrknlib.load_materials("absent.mtl"); return error; }},
    .{"load_image", () -> string { _, error := mrknlib.load_image("absent.png"); return error; }},
    .{"load_image of a program", () -> string { _, error := mrknlib.load_image(not_an_image()); return error; }},
    .{"load_image_raw", () -> string { _, error := mrknlib.load_image_raw("absent.raw", 1, 1, .UNCOMPRESSED_GRAYSCALE); return error; }},
    .{"load_image_raw without a size", () -> string { _, error := mrknlib.load_image_raw(not_an_image(), -1, 1, .UNCOMPRESSED_GRAYSCALE); return error; }},
    .{"load_image_raw with a wrong header", () -> string { _, error := mrknlib.load_image_raw(not_an_image(), 1, 1, .UNCOMPRESSED_GRAYSCALE, -1); return error; }},
    .{"load_image_raw of a short file", () -> string { _, error := mrknlib.load_image_raw(not_an_image(), 30000, 30000, .UNCOMPRESSED_GRAYSCALE); return error; }},
    .{"load_image_anim", () -> string { _, _, error := mrknlib.load_image_anim("absent.gif"); return error; }},
    .{"load_image_anim of a program", () -> string { _, _, error := mrknlib.load_image_anim(not_an_image()); return error; }},
    .{"export_image", () -> string { _, error := mrknlib.export_image(gray_image(), "absent folder/written.png"); return error; }},
    .{"export_image without pixels", () -> string { _, error := mrknlib.export_image(.{}, "written.png"); return error; }},
    .{"export_image_as_code", () -> string { _, error := mrknlib.export_image_as_code(gray_image(), IN_NO_FOLDER); return error; }},
    .{"export_image_as_code without pixels", () -> string { _, error := mrknlib.export_image_as_code(.{}, IN_NO_FOLDER); return error; }},
    .{"export_mesh", () -> string { _, error := mrknlib.export_mesh(mesh_with(CORNERS), "absent folder/written.obj"); return error; }},
    .{"export_mesh without finite numbers", () -> string { _, error := mrknlib.export_mesh(mesh_with(NO_NUMBERS), "written.obj"); return error; }},
    .{"export_mesh_as_code", () -> string { _, error := mrknlib.export_mesh_as_code(mesh_with(CORNERS), IN_NO_FOLDER); return error; }},
    .{"export_mesh_as_code of a wrong mesh", () -> string { _, error := mrknlib.export_mesh_as_code(.{vertices = CORNERS, vertex_count = 9}, IN_NO_FOLDER); return error; }},
    .{"load_file_data", () -> string { _, error := mrknlib.load_file_data("absent.bin"); return error; }},
    .{"load_file_text", () -> string { _, error := mrknlib.load_file_text("absent.txt"); return error; }},
    .{"save_file_data", () -> string { _, error := mrknlib.save_file_data(IN_NO_FOLDER, .[1]); return error; }},
    .{"save_file_text", () -> string { _, error := mrknlib.save_file_text(IN_NO_FOLDER, "one"); return error; }},
    .{"export_data_as_code", () -> string { _, error := mrknlib.export_data_as_code(.[1], IN_NO_FOLDER); return error; }},
    .{"file_copy", () -> string { _, error := mrknlib.file_copy("absent.txt", "written.txt"); return error; }},
    .{"file_move", () -> string { _, error := mrknlib.file_move("absent.txt", "written.txt"); return error; }},
    .{"file_move of a folder", () -> string { _, error := mrknlib.file_move("modules", "written.txt"); return error; }},
    .{"file_text_find_index", () -> string { _, error := mrknlib.file_text_find_index("absent.txt", "one"); return error; }},
    .{"file_text_replace", () -> string { _, error := mrknlib.file_text_replace("absent.txt", "one", "two"); return error; }},
    .{"file_text_replace of nothing", () -> string { _, error := mrknlib.file_text_replace("absent.txt", "", "two"); return error; }},
    .{"load_directory_files", () -> string { _, error := mrknlib.load_directory_files("absent folder"); return error; }},
    .{"load_directory_files with a filter", () -> string { _, error := mrknlib.load_directory_files("absent folder", ".png", true); return error; }},
    .{"load_automation_event_list", () -> string { _, error := mrknlib.load_automation_event_list("absent.txt"); return error; }},
    .{"load_automation_event_list of a program", () -> string { _, error := mrknlib.load_automation_event_list(not_an_image()); return error; }},
    .{"export_automation_event_list", () -> string { _, error := mrknlib.export_automation_event_list(.{}, IN_NO_FOLDER); return error; }},
    .{"export_automation_event_list of a wrong event", () -> string {
        list: mrknlib.AutomationEventList;
        array_add(*list.events, .{frame = -1});
        defer array_free(list.events);
        _, error := mrknlib.export_automation_event_list(list, "written.txt");
        return error;
    }},
];

FAILING_SHADERS :: Failing_Call.[
    .{"load_shader", () -> string { _, error := mrknlib.load_shader("absent.vs", ""); return error; }},
    .{"load_shader_from_memory", () -> string { _, error := mrknlib.load_shader_from_memory("", SHADER_WITH_AN_ERROR); return error; }},
];

SILENT_CALLS :: Failing_Call.[
    .{"is_image_valid", () -> string { _, error := mrknlib.is_image_valid(.{}); return error; }},
    .{"get_directory_file_count", () -> string { _, error := mrknlib.get_directory_file_count("absent folder"); return error; }},
    .{"load_image_from_memory", () -> string { _, error := mrknlib.load_image_from_memory("png", .[1]); return error; }},
    .{"load_image_anim_from_memory", () -> string { _, _, error := mrknlib.load_image_anim_from_memory("gif", .[1]); return error; }},
    .{"export_image_to_memory", () -> string { _, error := mrknlib.export_image_to_memory(.{}, "png"); return error; }},
];

expect_one_message :: (calls: [] Failing_Call) {
    for calls {
        received.count = 0;
        error := it.run();
        require(error.count > 0, "% succeeded", it.name);
        require(received.count == 1 && received[0].level == .WARNING && received[0].text == error,
            "% gives the error \"%\" and the messages %", it.name, error, received);
    }
}

decline_every_file :: (declined: bool) {
    using mrknlib;
    set_load_file_data_callback(ifx declined then (name: string, state: *void) -> data: [] u8, ok: bool { return .[], false; } else null);
    set_load_file_text_callback(ifx declined then (name: string, state: *void) -> text: string, ok: bool { return "", false; } else null);
    set_save_file_data_callback(ifx declined then (name: string, data: [] u8, state: *void) -> bool { return false; } else null);
    set_save_file_text_callback(ifx declined then (name: string, text: string, state: *void) -> bool { return false; } else null);
}

check_callback_that_fails_to_load :: () {
    mrknlib.set_trace_log_callback(receive_and_fail);
    defer mrknlib.set_trace_log_callback(receive);
    expect_one_message(FAILING_CALLS);

    for 1..2 {
        received.count = 0;
        mrknlib.trace_log(.INFO, "Checkpoint %", it);
        require(received.count == 1 && received[0].text == tprint("Checkpoint %", it), "message % arrives as %", it, received);
    }
}

check_library_errors :: () {
    mrknlib.set_trace_log_level(.INFO);
    expect_one_message(FAILING_CALLS);
    #if VULKAN expect_one_message(FAILING_SHADERS);
    decline_every_file(true);
    expect_one_message(FAILING_CALLS);
    #if VULKAN expect_one_message(FAILING_SHADERS);
    decline_every_file(false);

    received.count = 0;
    for SILENT_CALLS require(it.run().count > 0, "% succeeded", it.name);
    require(!received.count, "questions and data in memory give the messages %", received);

    check_callback_that_fails_to_load();

    mrknlib.set_trace_log_level(.ERROR);
    received.count = 0;
    for FAILING_CALLS require(it.run().count > 0, "% succeeded above the level of its message", it.name);
    require(!received.count, "a level above WARNING still delivers %", received);
    print("% failing calls\n", FAILING_CALLS.count);
}

check_child :: (mode: string, exit_code: s32, expected: string, expected_errors := "") {
    result, output, errors, timed_out := run_command(get_path_of_running_executable(), mode,
        capture_and_return_output = true, timeout_ms = 20000);
    require(!timed_out && result.type == .EXITED, "child % did not finish", mode);
    require(result.exit_code == exit_code, "child % exited %, expected %", mode, result.exit_code, exit_code);
    require(output == expected, "child % wrote \"%\", expected \"%\"", mode, output, expected);
    require(errors == expected_errors, "child % wrote the errors \"%\", expected \"%\"", mode, errors, expected_errors);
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

check_messages_with_a_window :: () {
    using mrknlib;
    UNFINISHED :: "Frame discarded. Call end_mode_2d() before the frame ends.";
    set_trace_log_callback(receive);
    set_config_flags(.WINDOW_HIDDEN);
    opened, error := init_window(64, 48, "mrknlib messages");
    require(opened, error);
    received.count = 0;
    for 1..3 {
        begin_drawing();
        begin_mode_2d(.{});
        shown:, error = end_drawing();
        require(!shown && error == UNFINISHED, "the unfinished frame gives the error \"%\"", error);
    }
    require(received.count == 1 && received[0].level == .WARNING && received[0].text == UNFINISHED,
        "three unfinished frames give the messages %", received);
    check_loading();
    close_window();
    print("PASS messages with a window\n");
}

compressed_picture :: () -> string {
    file := talloc_string(128 + 8);
    memset(file.data, 0, file.count);
    write :: (file: string, offset: s64, value: $T) { (cast(*T) (file.data + offset)).* = value; }
    memcpy(file.data, "DDS ".data, 4);
    write(file, 4, cast(u32) 124);
    write(file, 12, cast(u32) 4);
    write(file, 16, cast(u32) 4);
    write(file, 76, cast(u32) 32);
    write(file, 80, cast(u32) 4);
    memcpy(file.data + 84, "DXT1".data, 4);
    return file;
}

supply_tile :: (name: string, state: *void) -> data: [] u8, ok: bool {
    if name == {
        case "tile.obj"; return cast([] u8) copy_string(TILE_MODEL), true;
        case "tile.mtl"; return cast([] u8) copy_string("newmtl tile\nmap_Kd tile.dds\n"), true;
        case "tile.dds"; return cast([] u8) copy_string(tile_picture), true;
    }
    return .[], false;
}

check_loading :: () {
    using mrknlib;
    tile_picture = compressed_picture();
    set_load_file_data_callback(supply_tile);
    defer set_load_file_data_callback(null);
    expect_one_message(.[
        .{"load_texture without a file", () -> string { _, error := load_texture("absent.png"); return error; }},
        .{"load_texture of compressed pixels", () -> string { _, error := load_texture("tile.dds"); return error; }}
    ]);

    for TraceLogCallback.[receive, receive_and_fail, receive_and_load_tile] {
        set_trace_log_callback(it);
        received.count = 0;
        model, error := load_model("tile.obj");
        require(!error, "the model gives the error \"%\"", error);
        unload_model(model);
        require(received.count == 1 && contains(received[0].text, "is left out. Compressed images cannot become textures"),
            "a model with a compressed picture gives the messages %", received);
    }
    set_trace_log_callback(receive);

    #if VULKAN {
        expect_one_message(FAILING_SHADERS);
    } else {
        for FAILING_SHADERS {
            received.count = 0;
            refused := it.run();
            it.run();
            require(received.count == 1 && received[0].text == refused, "% twice gives the messages %", it.name, received);
        }
    }
}

main :: () {
    arguments := get_command_line_arguments();
    if arguments.count > 1 {
        if arguments[1] == {
            case "output"; write_default_output(); return;
            case "error"; mrknlib.load_font(ABSENT_FONT); return;
            case "error-callback"; mrknlib.set_trace_log_callback(receive); mrknlib.load_font(ABSENT_FONT); return;
            case "error-hidden"; mrknlib.set_trace_log_level(.ERROR); mrknlib.load_font(ABSENT_FONT); return;
            case "window"; check_messages_with_a_window(); return;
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

    Environment.SetEnvironmentVariableA("SDL_AUDIO_DRIVER", "mrknlib-missing");
    check_library_errors();

    check_child("output", 0, DEFAULT_OUTPUT);
    check_child("error", 0, "", tprint("Could not read %. It does not exist.\n", ABSENT_FONT));
    check_child("error-callback", 0, "");
    check_child("error-hidden", 0, "");
    check_child("fatal", 1, "FATAL: cannot open level.dat\n");
    check_child("fatal-callback", 0, "still running\n");
    check_child("fatal-disabled", 0, "still running\n");
    print("PASS trace messages\n");
}
