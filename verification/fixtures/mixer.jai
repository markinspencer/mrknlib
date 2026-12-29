#import "Basic";
#import "Math";
mixing :: #import "mrknlib/mixer";

RATE :: 48000;
PERIOD :: 480;
FADE :: 256;
EXACT :: 0.0000002;
FILTERED :: 0.002;

Frame :: [2] float32;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

near :: (value: float32, expected: float64, tolerance: float64 = EXACT) -> bool {
    return abs(value - expected) <= tolerance;
}

require_frame :: (frame: Frame, left: float64, right: float64, tolerance: float64, label: string, index: s64) {
    require(near(frame[0], left, tolerance) && near(frame[1], right, tolerance),
        "% has % % instead of % % at frame %", label, frame[0], frame[1], left, right, index);
}

open :: () -> *mixing.Mixer {
    mixer := mixing.open(RATE, PERIOD);
    require(mixer != null, "the mixer did not open");
    return mixer;
}

listen :: (mixer: *mixing.Mixer, frames: s64, rate := RATE) -> [] Frame {
    heard := NewArray(frames, Frame,, temp);
    mixing.mix(mixer, .{frames * 2, xx heard.data}, 2, rate);
    return heard;
}

add_sound :: (mixer: *mixing.Mixer, values: [] float32, channels := 1, rate := RATE) -> *mixing.Voice {
    samples := New(mixing.Samples);
    samples.values = array_copy(values);
    samples.channels = channels;
    voice := mixing.add_sound(mixer, samples, rate);
    require(voice != null, "the mixer refused a sound");
    return voice;
}

tone :: (frames: s64, frequency: float64, rate := RATE, volume := 0.5) -> [] float32 {
    values := NewArray(frames, float32,, temp);
    for * values it.* = cast(float32) (volume * sin(TAU * frequency * it_index / rate));
    return values;
}

counter :: (frames: s64, first := 1) -> [] float32 {
    values := NewArray(frames, float32,, temp);
    for * values it.* = cast(float32) (first + it_index) / 65536;
    return values;
}

check_levels_and_order :: () {
    mixer := open();
    defer mixing.close(mixer);
    stereo := NewArray(1000 * 2, float32,, temp);
    for 0..999 {
        stereo[it * 2] = cast(float32) (it + 1) / 4096;
        stereo[it * 2 + 1] = -cast(float32) (it + 1) / 8192;
    }
    a := add_sound(mixer, stereo, channels = 2);
    b := add_sound(mixer, counter(700));
    mixing.set_volume(b, 0.5);
    mixing.start(a);
    require_silence(listen(mixer, 0), "nothing");
    first := listen(mixer, 100);
    mixing.start(b);
    rest := listen(mixer, 1100);
    for first require_frame(it, (it_index + 1) / 4096.0, -(it_index + 1) / 8192.0, EXACT, "a stereo sound", it_index);
    for rest {
        left := ifx it_index < 900 then (it_index + 101) / 4096.0 else 0;
        other := ifx it_index < 700 then (it_index + 1) / 131072.0 else 0;
        require_frame(it, left + other, -left / 2 + other, EXACT, "two sounds", it_index);
    }
    require(!mixing.is_playing(a) && !mixing.is_playing(b), "a sound plays after its end");
    require(mixing.frames_played(a) == 1000 && mixing.frames_played(b) == 700, "% and % frames were played instead of 1000 and 700",
        mixing.frames_played(a), mixing.frames_played(b));
    print("Levels and order\n");
}

require_silence :: (frames: [] Frame, label: string) {
    for frames require_frame(it, 0, 0, 0, label, it_index);
}

check_restart_and_stop :: () {
    mixer := open();
    defer mixing.close(mixer);
    voice := add_sound(mixer, counter(5000));
    mixing.start(voice);
    listen(mixer, 700);
    mixing.start(voice);
    for listen(mixer, 700) require_frame(it, (it_index + 1) / 65536.0, (it_index + 1) / 65536.0, EXACT, "a restarted sound", it_index);
    mixing.stop(voice);
    require(!mixing.is_playing(voice), "a stopped sound plays");
    require_silence(listen(mixer, 600), "a stopped sound");
    mixing.resume(voice);
    require_silence(listen(mixer, 600), "a stopped sound after resume");
    mixing.start(voice);
    for listen(mixer, 10) require_frame(it, (it_index + 1) / 65536.0, (it_index + 1) / 65536.0, EXACT, "a sound after stop", it_index);
    print("Restart and stop\n");
}

check_pause :: () {
    mixer := open();
    defer mixing.close(mixer);
    FRAMES :: 6000;
    paused := add_sound(mixer, counter(FRAMES));
    other := add_sound(mixer, counter(FRAMES * 2, first = 1000));
    mixing.set_pan(paused, -1);
    mixing.set_pan(other, 1);
    mixing.start(paused);
    mixing.start(other);
    heard: [..] Frame;
    array_add(*heard, ..listen(mixer, 1001));
    mixing.pause(paused);
    require(!mixing.is_playing(paused) && mixing.is_playing(other), "a pause reaches the wrong sound");
    array_add(*heard, ..listen(mixer, 2000));
    mixing.resume(paused);
    require(mixing.is_playing(paused), "a resumed sound does not play");
    array_add(*heard, ..listen(mixer, 7000));

    for heard {
        require(near(it[1], (it_index + 1000) / 65536.0), "a pause changes another sound at frame %", it_index);
        expected: float64;
        if it_index < 1001 + FADE {
            fade := clamp(it_index - 1001 + 0.5, 0, FADE) / FADE;
            expected = (it_index + 1) / 65536.0 * (1 - fade);
        } else if it_index >= 3001 && it_index < 3001 + FRAMES - 1001 - FADE {
            fade := min((it_index - 3001 + 0.5) / FADE, 1.0);
            expected = (it_index - 3001 + 1001 + FADE + 1) / 65536.0 * fade;
        }
        require(near(it[0], expected), "a pause gives % instead of % at frame %", it[0], expected, it_index);
    }

    mixing.start(paused);
    mixing.pause(paused);
    require_silence_left(listen(mixer, 600), "a sound that was paused before it was heard");
    mixing.resume(paused);
    for listen(mixer, 100) require(near(it[0], (it_index + 1) / 65536.0), "the start of a sound is softer after a pause at frame %", it_index);
    array_free(heard);
    print("Pause and resume\n");
}

require_silence_left :: (frames: [] Frame, label: string) {
    for frames require(it[0] == 0, "% gives % at frame %", label, it[0], it_index);
}

check_pan_and_volume :: () {
    mixer := open();
    defer mixing.close(mixer);
    LEVEL :: 0.5;
    values := NewArray(100, float32,, temp);
    for * values it.* = LEVEL;
    voice := add_sound(mixer, values);
    Case :: struct {
        pan: float32;
        left, right: float64;
    }
    CASES :: Case.[
        .{0, 1, 1},
        .{-1, 1, 0},
        .{1, 0, 1},
        .{0.5, 0.25 * (3 - 0.0625) / 1.375, 1},
        .{-0.5, 1, 0.25 * (3 - 0.0625) / 1.375},
        .{0.1, 0.45 * (3 - 0.2025) / 1.375, 1},
        .{7, 0, 1},
        .{-7, 1, 0},
    ];
    for CASES for volume: float32.[1, 0.25, 0] for master: float32.[1, 0.5] {
        mixing.set_pan(voice, it.pan);
        mixing.set_volume(voice, volume);
        mixing.set_volume(mixer, master);
        mixing.start(voice);
        factor := LEVEL * cast(float64) volume * master;
        for frame, index: listen(mixer, 100) require_frame(frame, it.left * factor, it.right * factor, EXACT, tprint("a pan of %", it.pan), index);
    }
    print("Pan and volume\n");
}

check_clipping :: () {
    mixer := open();
    defer mixing.close(mixer);
    values := NewArray(100, float32,, temp);
    for * values it.* = ifx it_index % 2 then -0.75 else 0.75;
    voices: [2] *mixing.Voice;
    for * voices it.* = add_sound(mixer, values);
    for master: float32.[1, 0.5] {
        mixing.set_volume(mixer, master);
        for voices mixing.start(it);
        expected := ifx master == 1 then 1.0 else 0.75;
        for listen(mixer, 100) {
            wanted := ifx it_index % 2 then -expected else expected;
            require_frame(it, wanted, wanted, EXACT, "a mix above full volume", it_index);
        }
    }
    print("Clipping\n");
}

check_pitch :: () {
    Case :: struct {
        rate: s64;
        pitch: float64;
        device_rate: s64;
    }
    CASES :: Case.[.{48000, 2, 48000}, .{48000, 0.5, 48000}, .{44100, 1, 48000}, .{48000, 1.5, 44100}, .{22050, 0.8, 48000}, .{48000, 1, 96000}];
    FREQUENCY :: 500.0;
    VOLUME :: 0.5;
    SETTLED :: 200;
    for CASES {
        mixer := open();
        defer mixing.close(mixer);
        voice := add_sound(mixer, tone(it.rate / 5, FREQUENCY, it.rate), rate = it.rate);
        mixing.set_pitch(voice, xx it.pitch);
        mixing.start(voice);
        heard: [..] Frame;
        while mixing.is_playing(voice) {
            array_add(*heard, ..listen(mixer, PERIOD, it.device_rate));
            require(heard.count < it.device_rate, "pitch % never ends", it.pitch);
        }
        frames := cast(s64) ceil(it.device_rate / 5 / it.pitch);
        require(heard.count >= frames && heard.count < frames + PERIOD, "pitch % ends after % frames instead of %", it.pitch, heard.count, frames);
        for frame, index: heard {
            expected := VOLUME * sin(TAU * FREQUENCY * it.pitch * index / it.device_rate);
            if index >= SETTLED && index < frames - SETTLED require_frame(frame, expected, expected, FILTERED, tprint("pitch %", it.pitch), index);
            if index >= frames require_frame(frame, 0, 0, 0, "the time after the end", index);
        }
        array_free(heard);
        reset_temporary_storage();
    }
    print("Pitch\n");
}

check_tones_that_get_too_high :: () {
    FILE_RATE :: 192000;
    SETTLED :: 100;
    for pitch: float32.[4, 8] for frequency: float64.[8000, 10000, 20000] {
        mixer := open();
        defer mixing.close(mixer);
        voice := add_sound(mixer, tone(FILE_RATE / 5, frequency, FILE_RATE), rate = FILE_RATE);
        mixing.set_pitch(voice, pitch);
        mixing.start(voice);
        for listen(mixer, FILE_RATE / 5 / 32 - SETTLED) {
            if it_index >= SETTLED require_frame(it, 0, 0, FILTERED, tprint("a tone of % Hz with pitch %", frequency, pitch), it_index);
        }
        reset_temporary_storage();
    }
    print("Tones that get too high\n");
}

check_changes_while_playing :: () {
    mixer := open();
    defer mixing.close(mixer);
    CYCLES_PER_FRAME :: 0.01;
    VOLUME :: 0.5;
    voice := add_sound(mixer, tone(RATE * 4, CYCLES_PER_FRAME * RATE));
    mixing.start(voice);
    position: float64;
    pitch: float64 = 1;
    rate, count := RATE, 0;
    for step: 0..199 {
        if step % 3 == 0 pitch = float64.[1, 1.25, 0.5, 2, 1, 0.75][(step / 3) % 6];
        if step % 40 == 20 rate = ifx rate == RATE then 44100 else RATE;
        mixing.set_pitch(voice, xx pitch);
        for listen(mixer, 100 + step % 7, rate) {
            expected := VOLUME * sin(TAU * CYCLES_PER_FRAME * position);
            require_frame(it, expected, expected, FILTERED, tprint("pitch % at % Hz", pitch, rate), count);
            position += pitch * RATE / rate;
            count += 1;
        }
        played := mixing.frames_played(voice);
        require(abs(played - position) <= 2, "% frames were played instead of %", played, position);
        reset_temporary_storage();
    }
    print("Changes of pitch and device\n");
}

check_end_with_filter :: () {
    mixer := open();
    defer mixing.close(mixer);
    FRAMES :: 1000;
    values := NewArray(FRAMES, float32,, temp);
    values[FRAMES - 1] = 0.5;
    voice := add_sound(mixer, values);
    mixing.set_pitch(voice, 0.5);
    mixing.start(voice);
    heard := listen(mixer, FRAMES * 2 + 100);
    require(near(heard[(FRAMES - 1) * 2][0], 0.5, FILTERED), "the last sample is % instead of 0.5", heard[(FRAMES - 1) * 2][0]);
    require(!mixing.is_playing(voice) && mixing.frames_played(voice) == FRAMES, "the end plays % frames", mixing.frames_played(voice));
    print("End\n");
}

check_whole_sound_through_filter :: () {
    FRAMES :: 1000;
    LEVEL :: 0.5;
    values := NewArray(FRAMES, float32,, temp);
    for * values it.* = LEVEL;
    for pitch: float32.[0.5, 1, 1.5, 3] for period: s64.[7, 64, 480] {
        mixer := open();
        defer mixing.close(mixer);
        voice := add_sound(mixer, values, rate = 44100);
        mixing.set_pitch(voice, pitch);
        mixing.start(voice);
        total: float64;
        while mixing.is_playing(voice) for listen(mixer, period) total += it[0];
        expected := LEVEL * FRAMES * (RATE / 44100.0) / pitch;
        require(abs(total / expected - 1) < 0.002, "a sound with pitch % gives % in pieces of % instead of %", pitch, total, period, expected);
    }
    print("Whole sound through the filter\n");
}

check_restart_with_filter :: () {
    values := tone(5000, 500, rate = 44100);
    for pitch: float32.[0.3, 1, 2.7] for before_restart: s64.[1, 333, 700] {
        mixer := open();
        defer mixing.close(mixer);
        voice := add_sound(mixer, values, rate = 44100);
        mixing.set_pitch(voice, pitch);
        mixing.start(voice);
        first := listen(mixer, 700);
        mixing.start(voice);
        listen(mixer, before_restart);
        mixing.start(voice);
        for listen(mixer, 700) {
            require_frame(it, first[it_index][0], first[it_index][1], EXACT, tprint("a sound with pitch % that starts again", pitch), it_index);
        }
    }
    print("Restart with a filter\n");
}

check_streams :: () {
    BUFFER :: 700;
    for size: s64.[8, 16, 32] for channels: 1..2 {
        mixer := open();
        defer mixing.close(mixer);
        voice := mixing.add_stream(mixer, RATE, size, channels, BUFFER);
        require(voice != null, "the mixer refused a stream");
        mixing.start(voice);
        require_silence(listen(mixer, 333), "an empty stream");
        next, heard := 0, 0;
        for 1..40 {
            while mixing.has_room(voice) {
                block := stream_block(size, channels, BUFFER, next);
                mixing.fill(voice, block.data, BUFFER);
                next += BUFFER;
            }
            for listen(mixer, 333) {
                left, right := stream_value(size, heard * channels), stream_value(size, heard * channels + channels - 1);
                require_frame(it, left, right, EXACT, tprint("a stream with % bits and % channels", size, channels), heard);
                heard += 1;
            }
            require(mixing.frames_played(voice) == heard, "% frames were played instead of %", mixing.frames_played(voice), heard);
        }
        reset_temporary_storage();
    }
    print("Streams\n");
}

stream_value :: (size: s64, index: s64) -> float64 {
    step := (index * 7) % 251 - 125;
    return ifx size == 8 then step / 128.0 else step * 250 / 32768.0;
}

stream_block :: (size: s64, channels: s64, frames: s64, first: s64) -> [] u8 {
    block := NewArray(frames * channels * size / 8, u8,, temp);
    for 0..frames * channels - 1 {
        value := stream_value(size, first * channels + it);
        if size == {
            case 8;  block[it] = cast(u8) (value * 128 + 128);
            case 16; (cast(*s16) block.data)[it] = cast(s16) (value * 32768);
            case 32; (cast(*float32) block.data)[it] = cast(float32) value;
        }
    }
    return block;
}

check_short_and_missing_blocks :: () {
    BUFFER :: 500;
    for size: s64.[8, 16, 32] {
        mixer := open();
        defer mixing.close(mixer);
        voice := mixing.add_stream(mixer, RATE, size, 1, BUFFER);
        mixing.start(voice);
        mixing.fill(voice, stream_block(size, 1, 120, 1000).data, 120);
        mixing.fill(voice, stream_block(size, 1, BUFFER, 2000).data, BUFFER);
        require(!mixing.has_room(voice), "a full stream has room");
        for listen(mixer, 1500) {
            expected: float64;
            if it_index < 120 expected = stream_value(size, 1000 + it_index);
            else if it_index >= BUFFER && it_index < BUFFER * 2 expected = stream_value(size, 1500 + it_index);
            require_frame(it, expected, expected, EXACT, tprint("a short block with % bits", size), it_index);
        }
        require(mixing.has_room(voice) && mixing.is_playing(voice), "a stream ends without samples");
        mixing.fill(voice, stream_block(size, 1, BUFFER, 0).data, BUFFER);
        mixing.stop(voice);
        mixing.start(voice);
        require_silence(listen(mixer, BUFFER), "a stream that starts again");
        reset_temporary_storage();
    }
    print("Short and missing blocks\n");
}

check_clock_of_starved_stream :: () {
    BUFFER :: 500;
    REACH :: 24;
    for pitch: float32.[0.5, 0.9, 1, 2, 3] {
        mixer := open();
        defer mixing.close(mixer);
        voice := mixing.add_stream(mixer, RATE, 32, 1, BUFFER);
        mixing.set_pitch(voice, pitch);
        mixing.start(voice);
        edge := cast(s64) (REACH * max(pitch, 1)) + 2;
        compared := 0;
        highest: float64;
        for block: 0..2 {
            first := block * BUFFER;
            mixing.fill(voice, counter(BUFFER, first).data, BUFFER);
            for 1..80 {
                heard := listen(mixer, 20);
                frame := heard[19][0] * 65536.0;
                is_new := frame > highest;
                highest = max(highest, frame);
                if !is_new || frame < first + edge || frame > first + BUFFER - edge continue;
                compared += 1;
                played := mixing.frames_played(voice);
                require(abs(played - frame) <= pitch + 1, "at pitch % frame % is heard and the clock says %", pitch, frame, played);
            }
            played := mixing.frames_played(voice);
            require(played == first + BUFFER, "at pitch % a stream without samples has played % frames instead of %", pitch, played, first + BUFFER);
        }
        require(compared > 15, "only % places were compared at pitch %", compared, pitch);
        reset_temporary_storage();
    }
    print("Clock of a starved stream\n");
}

Source :: struct {
    size: s64;
    channels: s64;
    next: s64;
    calls: s64;
}

give_values :: (buffer: *void, frames: u32, data: *void) {
    source := cast(*Source) data;
    block := stream_block(source.size, source.channels, frames, source.next);
    memcpy(buffer, block.data, block.count);
    source.next += frames;
    source.calls += 1;
}

give_nothing :: (buffer: *void, frames: u32, data: *void) {
}

check_callbacks :: () {
    for size: s64.[8, 16, 32] for channels: 1..2 {
        mixer := open();
        defer mixing.close(mixer);
        source := Source.{size = size, channels = channels};
        voice := mixing.add_stream(mixer, RATE, size, channels, PERIOD);
        mixing.set_callback(voice, .{give_values, *source});
        require_silence(listen(mixer, 100), "a callback before the start");
        require(source.calls == 0, "a callback runs before the start");
        mixing.start(voice);
        for listen(mixer, 3000) {
            left, right := stream_value(size, it_index * channels), stream_value(size, it_index * channels + channels - 1);
            require_frame(it, left, right, EXACT, tprint("a callback with % bits and % channels", size, channels), it_index);
        }
        require(source.next == 3000, "a callback gave % frames instead of 3000", source.next);
        mixing.pause(voice);
        listen(mixer, FADE);
        paused_at := source.next;
        listen(mixer, 1000);
        require(source.next == paused_at && paused_at == 3000 + FADE, "a paused callback gives % frames", source.next - 3000);
        mixing.set_callback(voice, .{give_nothing, null});
        mixing.resume(voice);
        require_silence(listen(mixer, 1000), "a callback that writes nothing");
        mixing.set_callback(voice, .{});
        require_silence(listen(mixer, 1000), "a removed callback");
        require(source.next == paused_at, "a removed callback runs");
        reset_temporary_storage();
    }
    print("Callbacks\n");
}

halve :: (buffer: *void, frames: u32, data: *void) {
    samples := cast(*float32) buffer;
    for 0..cast(s64) frames * 2 - 1 samples[it] *= 0.5;
}

add_a_quarter :: (buffer: *void, frames: u32, data: *void) {
    samples := cast(*float32) buffer;
    for 0..cast(s64) frames * 2 - 1 samples[it] += 0.25;
}

keep_left :: (buffer: *void, frames: u32, data: *void) {
    samples := cast(*float32) buffer;
    for 0..cast(s64) frames - 1 samples[it * 2 + 1] = 0;
    (cast(*s64) data).* += frames;
}

check_processors :: () {
    mixer := open();
    defer mixing.close(mixer);
    LEVEL :: 0.5;
    values := NewArray(RATE, float32,, temp);
    for * values it.* = LEVEL;
    a, b := add_sound(mixer, values), add_sound(mixer, values);
    mixing.set_volume(a, 0.5);
    mixing.set_pan(b, 1);
    mixing.start(a);
    mixing.start(b);
    expect :: (mixer: *mixing.Mixer, label: string, left: float64, right: float64) {
        for listen(mixer, 700) require_frame(it, left, right, EXACT, label, it_index);
    }
    expect(mixer, "no processor", 0.25, 0.75);
    mixing.attach(a, .{halve, null});
    expect(mixer, "a processor on one sound", 0.125, 0.625);
    mixing.attach(a, .{add_a_quarter, null});
    expect(mixer, "half, then a quarter more", 0.25, 0.75);
    mixing.detach(a, halve);
    expect(mixer, "a quarter more", 0.375, 0.875);
    mixing.attach(a, .{halve, null});
    expect(mixer, "a quarter more, then half", 0.1875, 0.6875);
    frames: s64;
    mixing.attach(b, .{keep_left, *frames});
    expect(mixer, "a processor before the pan", 0.1875, 0.1875);
    require(frames == 700, "a processor got % frames instead of 700", frames);
    mixing.attach(mixer, .{halve, null});
    mixing.attach(mixer, .{add_a_quarter, null});
    mixer.volume = 0.5;
    expect(mixer, "processors of the mix", 0.171875, 0.171875);
    require(mixing.detach(mixer, halve) && !mixing.detach(mixer, halve), "a processor of the mix is detached twice");
    expect(mixer, "one processor of the mix", 0.21875, 0.21875);
    mixing.attach(a, .{halve, null});
    require(mixing.detach(a, halve) && mixing.detach(a, add_a_quarter) && mixing.detach(b, keep_left), "a processor is missing");
    require(!mixing.detach(a, halve), "a processor attached twice stays after a detach");
    mixing.detach(mixer, add_a_quarter);
    mixer.volume = 1;
    expect(mixer, "no processor again", 0.25, 0.75);
    print("Processors\n");
}

check_shared_samples :: () {
    mixer := open();
    defer mixing.close(mixer);
    source := add_sound(mixer, counter(3000));
    alias := mixing.add_sound(mixer, source.next_samples, RATE);
    mixing.start(alias);
    listen(mixer, 100);
    for 1..3 require(mixing.replace_start(source, counter(1000, first = 30000 + it)), "new samples are refused");
    for listen(mixer, 2900) require_frame(it, (it_index + 101) / 65536.0, (it_index + 101) / 65536.0, EXACT, "an alias that plays", it_index);
    for voice: *mixing.Voice.[alias, source] {
        mixing.start(voice);
        for listen(mixer, 3000) {
            expected := (ifx it_index < 1000 then 30003 + it_index else it_index + 1) / 65536.0;
            require_frame(it, expected, expected, EXACT, "new samples", it_index);
        }
    }
    mixing.start(alias);
    mixing.remove_voice(source);
    for listen(mixer, 100) require_frame(it, (30003 + it_index) / 65536.0, (30003 + it_index) / 65536.0, EXACT, "an alias without its source", it_index);
    print("Shared samples\n");
}

check_speakers :: () {
    mixer := open();
    defer mixing.close(mixer);
    values := NewArray(200, float32,, temp);
    for 0..99 {
        values[it * 2] = 0.5;
        values[it * 2 + 1] = -0.125;
    }
    voice := add_sound(mixer, values, channels = 2);
    for channels: s64.[1, 2, 6, 8] {
        mixing.start(voice);
        output := NewArray(100 * channels, float32,, temp);
        for * output it.* = 9;
        mixing.mix(mixer, output, channels, RATE);
        for output {
            channel := it_index % channels;
            expected := ifx channels == 1 then 0.1875 else ifx channel == 0 then 0.5 else ifx channel == 1 then -0.125 else 0.0;
            require(near(it, expected), "speaker % of % gets % instead of %", channel, channels, it, expected);
        }
    }
    print("Speakers\n");
}

check_voices_during_a_mix :: () {
    Change :: struct {
        mixer: *mixing.Mixer;
        started: *mixing.Voice;
        stopped: *mixing.Voice;
    }
    change_voices :: (buffer: *void, frames: u32, data: *void) {
        change := cast(*Change) data;
        mixing.start(change.started);
        mixing.stop(change.stopped);
    }
    mixer := open();
    defer mixing.close(mixer);
    values := NewArray(2000, float32,, temp);
    for * values it.* = 0.25;
    voices: [3] *mixing.Voice;
    for * voices it.* = add_sound(mixer, values);
    change := Change.{mixer, voices[0], voices[2]};
    mixing.attach(voices[1], .{change_voices, *change});
    mixing.start(voices[1]);
    mixing.start(voices[2]);
    for listen(mixer, 400) require_frame(it, 0.25, 0.25, EXACT, "a mix whose voices change", it_index);
    for listen(mixer, 400) require_frame(it, 0.5, 0.5, EXACT, "the next mix", it_index);
    print("Changes during a mix\n");
}

check_volume_before_a_start :: () {
    Change :: struct {
        mixer: *mixing.Mixer;
        started: *mixing.Voice;
    }
    change_volume_and_start :: (buffer: *void, frames: u32, data: *void) {
        change := cast(*Change) data;
        mixing.set_volume(change.mixer, 0.5);
        mixing.start(change.started);
    }
    mixer := open();
    defer mixing.close(mixer);
    values := NewArray(2000, float32,, temp);
    for * values it.* = 0.25;
    first, second := add_sound(mixer, values), add_sound(mixer, values);
    change := Change.{mixer, second};
    mixing.attach(first, .{change_volume_and_start, *change});
    mixing.start(first);
    for listen(mixer, 400) require_frame(it, 0.25, 0.25, EXACT, "a sound that starts after a change of the master volume", it_index);
    print("Master volume before a start\n");
}

check_stop_between_processors :: () {
    stop_voice :: (buffer: *void, frames: u32, data: *void) {
        mixing.stop(data);
    }
    mixer := open();
    defer mixing.close(mixer);
    voice := add_sound(mixer, tone(2000, 440));
    mixing.attach(voice, .{stop_voice, voice});
    mixing.attach(voice, .{halve, null});
    mixing.start(voice);
    require_silence(listen(mixer, 400), "a sound that stops before its last processor");
    print("Stop between processors\n");
}

check_processor_attached_again_during_a_block :: () {
    attach_again :: (owner: *$Owner) {
        mixing.detach(owner, halve);
        mixing.attach(owner, .{halve, null});
    }
    attach_again_to_voice :: (buffer: *void, frames: u32, data: *void) {
        attach_again(cast(*mixing.Voice) data);
    }
    attach_again_to_mix :: (buffer: *void, frames: u32, data: *void) {
        attach_again(cast(*mixing.Mixer) data);
    }
    mixer := open();
    defer mixing.close(mixer);
    values := NewArray(RATE, float32,, temp);
    for * values it.* = 0.5;
    voice := add_sound(mixer, values);
    mixing.attach(voice, .{halve, null});
    mixing.attach(voice, .{attach_again_to_voice, voice});
    mixing.attach(mixer, .{halve, null});
    mixing.attach(mixer, .{attach_again_to_mix, mixer});
    mixing.start(voice);
    for listen(mixer, 512) require_frame(it, 0.125, 0.125, EXACT, "processors that are attached again during a block", it_index);
    print("Processors attached again during a block\n");
}

main :: () {
    check_levels_and_order();
    check_restart_and_stop();
    check_pause();
    check_pan_and_volume();
    check_clipping();
    check_pitch();
    check_tones_that_get_too_high();
    check_changes_while_playing();
    check_end_with_filter();
    check_whole_sound_through_filter();
    check_restart_with_filter();
    check_streams();
    check_short_and_missing_blocks();
    check_clock_of_starved_stream();
    check_callbacks();
    check_processors();
    check_shared_samples();
    check_speakers();
    check_voices_during_a_mix();
    check_volume_before_a_start();
    check_stop_between_processors();
    check_processor_attached_again_during_a_block();
    print("PASS mixer\n");
}
