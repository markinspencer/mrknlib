#import "Basic";
mrknlib :: #import "mrknlib";

show_pads :: (path: string) -> string {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(480, 240, "mrknlib sound   A / D play or stop   V volume");
    if !ok return error;
    defer mrknlib.close_window();

    pads: [2] mrknlib.Sound;
    ok, error = mrknlib.init_audio_device();
    defer mrknlib.close_audio_device();
    if ok pads[0], error = mrknlib.load_sound(path);
    if !error pads[1], error = mrknlib.load_sound_alias(pads[0]);
    if error print("Drawing without sound. %\n", error);
    defer mrknlib.unload_sound(pads[0]);
    defer mrknlib.unload_sound_alias(pads[1]);

    keys :: mrknlib.KeyboardKey.[.A, .D];
    volume: float32 = 0.25;
    for pads mrknlib.set_sound_volume(it, volume);
    while !mrknlib.window_should_close() {
        reset_temporary_storage();

        if mrknlib.is_key_pressed(.V) {
            volume = ifx volume == 0.25 then 0.125 else 0.25;
            for pads mrknlib.set_sound_volume(it, volume);
        }
        for key, i: keys {
            if !mrknlib.is_key_pressed(key) || !mrknlib.is_sound_valid(pads[i]) continue;
            if mrknlib.is_sound_playing(pads[i]) {
                mrknlib.stop_sound(pads[i]);
                continue;
            }
            ok, error = mrknlib.play_sound(pads[i]);
            if error print("%\n", error);
        }

        ok, error = mrknlib.begin_drawing();
        if error return error;
        mrknlib.clear_background(.{17, 24, 39, 255});
        w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
        for key, i: keys {
            color := mrknlib.Color.{51, 65, 85, 255};
            if mrknlib.is_sound_playing(pads[i]) color = .{56, 189, 248, 255};
            if mrknlib.is_key_down(key) color = .{251, 146, 60, 255};
            x := cast(float32) (w / 2 + i * 160 - 144);
            mrknlib.draw_rectangle(.{x, cast(float32) (h / 2 - 64), 128, 128}, color);
        }
        ok, error = mrknlib.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count != 2 {
        print("Usage: sound.exe CLIP.wav\n");
        exit(1);
    }
    error := show_pads(args[1]);
    if error {
        print("%\n", error);
        exit(1);
    }
}
