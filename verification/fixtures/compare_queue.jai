#load "benchmark.jai";
#load "compare_driver.jai";
picture :: #import,dir "lighting";

queue_sun_enabled :: () -> bool {
    Compiler :: #import "Compiler";
    for arg: Compiler.get_build_options().compile_time_command_line {
        if arg == "compare_sun" return true;
    }
    return false;
}

QUEUE_SUN :: #run queue_sun_enabled();
#if QUEUE_SUN {
    #load "compare_sun.jai";
}

Queue_Case :: struct {
    name: string;
    marker: u8;
    fingerprint: string;
    draw: (texture: mrknlib.Texture2D);
}

INK :: mrknlib.Color.{249, 197, 65, 255};
CYAN :: mrknlib.Color.{26, 195, 210, 255};
PEACH :: mrknlib.Color.{241, 120, 94, 255};
LINE :: "ABCD1234ABCD1234ABCD1234ABCD1234ABCD1234ABCD1234ABCD1234ABCD1234ABCD1234ABCD1234";

accept :: (action: Code) #expand {
    ok, error := #insert action;
    if !ok || error check(false, error);
}

SHAPE_PASSES :: 3;

shapes :: (texture: mrknlib.Texture2D) {
    for 1..SHAPE_PASSES for y: 0..20 for x: 0..79 {
        accept(#code mrknlib.draw_rectangle(x * 10 + 1, y * 9 + 1, 7, 6, CYAN));
    }
    for 1..SHAPE_PASSES for y: 21..41 for x: 0..79 {
        accept(#code mrknlib.draw_line(.{xx (x * 10 + 1), xx (y * 9 + 4)}, .{xx (x * 10 + 8), xx (y * 9 + 4)}, 2, PEACH));
    }
    for 1..SHAPE_PASSES for y: 42..62 for x: 0..79 {
        accept(#code mrknlib.draw_circle(.{xx (x * 10 + 5), xx (y * 9 + 4)}, 3, INK));
    }
}

text_lines :: (texture: mrknlib.Texture2D) {
    for y: 0..43 accept(#code mrknlib.draw_text(LINE, 6, 13*y+3, 10, INK));
}

sprites :: (texture: mrknlib.Texture2D) {
    for y: 0..99 for x: 0..99 accept(#code mrknlib.draw_texture(texture, .{xx (8*x), xx (6*y)}));
}

queue_frame :: (work: Queue_Case, texture: mrknlib.Texture2D, renderer: mrknlib.RendererInfo, serial: bool) -> Compare_Frame {
    reset_temporary_storage();
    mrknlib.poll_input_events();
    check(!mrknlib.window_should_close(), "window closed during run");
    mrknlib.bench_state().frame = .{};
    start := ticks();
    owner, error := mrknlib.begin_frame(.{work.marker, 93, 221, 255});
    check(owner.status == .READY && !error, error);
    submit := ticks();
    work.draw(texture);
    submitted := ticks();
    _, reason, shown := mrknlib.end_frame(owner);
    finish := ticks();
    check(shown && !reason, reason);
    check(same_renderer(mrknlib.renderer_info(), renderer), "renderer or swapchain size changed during run");
    compare_clock = .{start, submit, submitted, finish};
    return record_frame(finish - start, submitted - submit, serial);
}

queue_case :: (config: Compare_Config, work: Queue_Case, texture: mrknlib.Texture2D, renderer: mrknlib.RendererInfo, title: string) {
    inspect := config.mode == "check";
    serialized := inspect || config.mode == "serialized";
    compare_case(work.name, work.fingerprint, ifx inspect then 1 else 0);
    if !inspect {
        for 1..config.warmup queue_frame(work, texture, renderer, serialized);
        if !serialized compare_drain();
    }
    samples := NewArray(ifx inspect then 1 else config.count, Compare_Frame);
    defer free(samples.data);
    first := ticks();
    for *sample: samples sample.* = queue_frame(work, texture, renderer, serialized);
    write_case(first, end_comparison(config.mode), samples);
    if inspect {
        path := tprint("%/%.bmp", config.output, work.name);
        check(picture.save_frame(title, path, WIDTH, HEIGHT, work.marker), path);
    }
}

main :: () {
    config := compare_config();
    check(config.selection == "queue", "expected queue");
    before_open := ticks();
    title := compare_open(config);
    defer free(title);
    before_texture := ticks();
    pixels: [5 * 4 * 4] u8;
    for i: 0..19 {
        pixels[4*i], pixels[4*i+1], pixels[4*i+2], pixels[4*i+3] = xx (30 + 35 * (i % 5)), xx (120 + 30 * (i / 5)), 203, 255;
    }
    texture, error := clamped_texture(5, 4, pixels);
    check(texture.id && !error, error);
    ready := ticks();

    colors := mrknlib.Color.[CYAN, PEACH, INK];
    camera: [12] float32;
    empty := Benchmark_Hash.fnv1a_hash(camera.data, size_of(type_of(camera)));
    cases: [..] Queue_Case;
    defer array_free(cases);
    array_add(*cases, ..Queue_Case.[
        .{"shapes", 17, sprint("%:63:%:%", 80 * SHAPE_PASSES, Benchmark_Hash.fnv1a_hash(colors.data, size_of(type_of(colors))), empty), shapes},
        .{"text", 18, sprint("44:10:%:%", Benchmark_Hash.fnv1a_hash(LINE.data, LINE.count), empty), text_lines},
        .{"sprites", 19, sprint("100:100:%:%", Benchmark_Hash.fnv1a_hash(pixels.data, pixels.count), empty), sprites}
    ]);
    #if QUEUE_SUN prepare_sun(*cases, pixels);
    prepared := ticks();
    renderer := compare_device();
    renderer.device_name = copy_string(renderer.device_name);
    defer free(renderer.device_name);
    write_setup(0, before_texture - before_open, ready - before_texture, prepared - ready);
    #if QUEUE_SUN {
        primer := queue_frame(.{marker = 23, draw = prime_sun}, texture, renderer, true);
        check(primer.native.draws == 1 && primer.native.instances == 1 && primer.native.indices == 6, "prime the sun shader");
    }
    for work, i: cases {
        entry := cases[ifx config.reverse then cases.count - 1 - i else i];
        if entry.name != "text" || QUEUE_TEXT queue_case(config, entry, texture, renderer, title);
        free(entry.fingerprint);
    }
    write_memory();
    #if QUEUE_SUN release_sun();
    check(mrknlib.unload_texture(texture), "release sprite texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS\n");
}
