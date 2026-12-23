#import "Basic";
mrknlib :: #import "mrknlib";

show_pads :: (path: string) -> string {
    ok, error := mrknlib.open_window("mrknlib sound   A / D play or stop   V volume", 480, 240);
    if !ok return error;
    defer mrknlib.close_window();

    sound: mrknlib.Sound;
    ok, error = mrknlib.open_audio();
    defer mrknlib.close_audio();
    if ok sound, error = mrknlib.load_sound(path);
    if error print("Drawing without sound. %\n", error);

    keys :: mrknlib.Key.[.A, .D];
    voices: [2] mrknlib.Voice;
    volume: float = 0.25;
    while true {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;

        if mrknlib.key_state(.V).press_count % 2 == 1 {
            volume = ifx volume == 0.25 then 0.125 else 0.25;
            for voices mrknlib.set_sound_volume(it, volume);
        }
        for key, i: keys {
            if !sound.id || mrknlib.key_state(key).press_count % 2 == 0 continue;
            if mrknlib.stop_sound(voices[i]) continue;
            voices[i], error = mrknlib.play_sound(sound, volume);
            if error print("%\n", error);
        }

        owner, start_error := mrknlib.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        w, h := mrknlib.window_size();
        for key, i: keys {
            color := mrknlib.Color.{51, 65, 85, 255};
            if mrknlib.is_sound_playing(voices[i]) color = .{56, 189, 248, 255};
            if mrknlib.key_state(key).held color = .{251, 146, 60, 255};
            x := cast(float32) (w / 2 + i * 160 - 144);
            mrknlib.draw_rectangle(x, cast(float32) (h / 2 - 64), 128, 128, color);
        }
        ok, error = mrknlib.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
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
