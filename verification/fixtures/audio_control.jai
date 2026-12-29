#import "Basic";
#import "File";
#import "Math";
#import "String";
#import "Thread";
#import "mrknlib";
SDL :: #import "Extensions/SDL3";
Temporary :: #import "Extensions/File";

RATE :: 44100;
PERIOD :: 1024;
BLOCK :: 512;
FADE :: 256;
EXACT :: 0.0000002;
FILTERED :: 0.002;

Frame :: [2] float32;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

accept :: (call: Code, place := #caller_location) #expand {
    ok, error := #insert call;
    require(ok && !error, "line %: %", place.line_number, error);
}

refuse :: (call: Code, reason := "", place := #caller_location) #expand {
    ok, error := #insert call;
    require(!ok && error.count > 0, "line %: a wrong call works", place.line_number);
    require(!reason || contains(error, reason), "line %: the reason is \"%\"", place.line_number, error);
}

refuse_result :: (error: string, place := #caller_location) {
    require(error.count > 0, "line %: a wrong call works", place.line_number);
}

Steps :: struct {
    heard: [..] Frame;
    recorded, next: Semaphore;
    finished: bool;
}

steps: Steps;

record :: (buffer_data: *void, frames: u32, user_data: *void) {
    if steps.finished return;
    require(frames <= BLOCK, "a processor gets % frames", frames);
    array_add(*steps.heard, ..[] Frame.{frames, xx buffer_data});
    signal(*steps.recorded);
    wait_for(*steps.next);
}

open_in_steps :: () {
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "dummy", .OVERRIDE);
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DUMMY_TIMESCALE", "0", .OVERRIDE);
    accept(#code init_audio_device());
    spec: SDL.SDL_AudioSpec;
    period: s32;
    known := SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *spec, *period);
    require(known && spec.freq == RATE && spec.channels == 2 && period == PERIOD, "the silent device has % and % frames", spec, period);
    steps = .{};
    init(*steps.recorded);
    init(*steps.next);
    accept(#code attach_audio_mixed_processor(record));
    wait_for(*steps.recorded);
}

close_in_steps :: () {
    steps.finished = true;
    signal(*steps.next);
    accept(#code detach_audio_mixed_processor(record));
    close_audio_device();
    destroy(*steps.recorded);
    destroy(*steps.next);
    array_free(steps.heard);
}

listen :: (frames: s64) -> [] Frame {
    require(frames % BLOCK == 0, "% frames are no whole blocks", frames);
    array_reset_keeping_memory(*steps.heard);
    for 1..frames / BLOCK {
        signal(*steps.next);
        wait_for(*steps.recorded);
    }
    return array_copy(steps.heard,, temp);
}

require_frame :: (label: string, frame: Frame, index: s64, left: float64, right: float64, tolerance: float64) {
    require(abs(frame[0] - left) <= tolerance && abs(frame[1] - right) <= tolerance,
        "% has % % instead of % % at frame %", label, frame[0], frame[1], left, right, index);
}

expect :: (label: string, heard: [] Frame, tolerance: float64, both: Code) #expand {
    for `frame, `index: heard {
        level: float64 = #insert both;
        require_frame(label, frame, index, level, level, tolerance);
    }
}

expect_sides :: (label: string, heard: [] Frame, tolerance: float64, left: Code, right: Code) #expand {
    for `frame, `index: heard require_frame(label, frame, index, #insert left, #insert right, tolerance);
}

expect_silence :: (label: string, frames := BLOCK * 2) {
    for listen(frames) require(it[0] == 0 && it[1] == 0, "% gives % % at frame %", label, it[0], it[1], it_index);
}

ramp :: (index: s64) -> float64 {
    return (index % 8000 + 1) * 4 / 32768.0;
}

wave_of :: (samples: [] s16, channels := 1, rate := RATE) -> Wave {
    return .{
        frame_count = cast(u32) (samples.count / channels),
        sample_rate = cast(u32) rate,
        sample_size = 16,
        channels = cast(u32) channels,
        data = .{samples.count * size_of(s16), xx samples.data}
    };
}

ramp_sound :: (frames: s64) -> Sound {
    samples := NewArray(frames, s16,, temp);
    for * samples it.* = cast(s16) (ramp(it_index) * 32768);
    sound, error := load_sound_from_wave(wave_of(samples));
    require(!error, error);
    return sound;
}

check_sounds :: () {
    open_in_steps();
    defer close_in_steps();
    sound := ramp_sound(20 * BLOCK);
    alias, error := load_sound_alias(sound);
    require(!error, error);

    accept(#code play_sound(sound));
    require(is_sound_playing(sound) && !is_sound_playing(alias), "the wrong sound plays");
    expect("a sound", listen(BLOCK * 2), EXACT, #code ramp(index));
    accept(#code pause_sound(sound));
    require(!is_sound_playing(sound), "a paused sound plays");
    listen(BLOCK);
    expect_silence("a paused sound");
    accept(#code resume_sound(sound));
    require(is_sound_playing(sound), "a resumed sound is silent");
    listen(BLOCK);
    expect("a resumed sound", listen(BLOCK), EXACT, #code ramp(index + BLOCK * 3 + FADE));

    accept(#code set_sound_volume(sound, 0.5));
    accept(#code set_sound_pan(sound, -1));
    accept(#code set_sound_pan(alias, 0.5));
    accept(#code play_sound(alias));
    CURVE :: 0.25 * (3 - 0.25 * 0.25) / 1.375;
    expect_sides("two copies with their own volume and side", listen(BLOCK), EXACT,
        #code ramp(index + BLOCK * 4 + FADE) / 2 + ramp(index) * CURVE, #code ramp(index));
    accept(#code stop_sound(sound));
    accept(#code stop_sound(alias));
    require(!is_sound_playing(sound) && !is_sound_playing(alias), "a stopped sound plays");
    expect_silence("a stopped sound");
    accept(#code set_sound_volume(sound, 1));
    accept(#code set_sound_pan(sound, 0));
    accept(#code play_sound(sound));
    expect("a sound after stop", listen(BLOCK), EXACT, #code ramp(index));
    accept(#code play_sound(sound));
    expect("a sound that starts again", listen(BLOCK * 20), EXACT, #code ramp(index));
    expect_silence("a sound after its end");
    require(!is_sound_playing(sound), "a sound plays after its end");

    refuse(#code set_sound_volume(sound, 1.5));
    refuse(#code set_sound_volume(sound, -0.1));
    refuse(#code set_sound_pitch(sound, 0));
    refuse(#code set_sound_pitch(sound, -1));
    refuse(#code set_sound_pitch(sound, 1001));
    refuse(#code set_sound_pitch(sound, FLOAT32_NAN));
    refuse(#code set_sound_pitch(sound, FLOAT32_INFINITY));
    refuse(#code set_sound_pan(sound, FLOAT32_NAN));
    accept(#code set_sound_pan(sound, 7));
    accept(#code play_sound(sound));
    expect_sides("a pan of 7", listen(BLOCK), EXACT, #code 0.0, #code ramp(index));
    accept(#code unload_sound(sound));
    expect_silence("a released sound");
    refuse(#code pause_sound(sound));
    refuse(#code resume_sound(sound));
    refuse(#code set_sound_pitch(sound, 1));
    refuse(#code set_sound_pan(sound, 0));
    accept(#code unload_sound_alias(alias));
    print("Sounds\n");
}

update_with_no_frames :: (sound: Sound, data: [] u8) -> bool, string {
    keep_data :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
        require(mode != .FREE || old_memory != data, "update_sound frees the caller's samples");
        return context.default_allocator.proc(mode, size, old_size, old_memory, context.default_allocator.data);
    }
    push_allocator(.{keep_data, data.data});
    ok, error := update_sound(sound, data, 0);
    return ok, error;
}

check_changed_copies_of_a_sound :: () {
    open_in_steps();
    defer close_in_steps();
    sound := ramp_sound(BLOCK);
    samples: [BLOCK * 4] float32;
    for * samples it.* = 0.25;
    data := [] u8.{BLOCK * size_of(float32), xx samples.data};

    longer := sound;
    longer.frame_count *= 2;
    refuse(#code update_sound(longer, .{size_of(type_of(samples)), xx samples.data}, BLOCK * 2), "room for 512 frames");
    wider := sound;
    wider.stream.channels = 2;
    refuse(#code update_sound(wider, array_view(data, 0, data.count - 1), BLOCK), "need 2048 bytes");
    accept(#code update_sound(wider, data, BLOCK));
    accept(#code play_sound(sound));
    expect("a sound with new samples", listen(BLOCK), EXACT, #code 0.25);

    six_channels: [6] s16;
    surround, error := load_sound_from_wave(wave_of(six_channels, 6));
    require(!error, error);
    accept(#code update_with_no_frames(surround, data));
    narrower := surround.stream;
    narrower.channels = 1;
    refuse(#code set_audio_stream_callback(narrower, halve), "1 or 2 channels");

    stream := stream_with(32, 1);
    fake := Sound.{stream = stream, frame_count = BLOCK};
    refuse(#code update_sound(fake, data, BLOCK), "audio stream");
    _, alias_error := load_sound_alias(fake);
    refuse_result(alias_error);
    print("Changed copies of a sound\n");
}

check_pitch :: () {
    open_in_steps();
    defer close_in_steps();
    FREQUENCY :: 441;
    tone: [RATE] s16;
    for * tone it.* = cast(s16) (16384 * sin(TAU * FREQUENCY * it_index / RATE));
    sound, error := load_sound_from_wave(wave_of(tone));
    require(!error, error);
    for pitch: float32.[1.5, 0.5] {
        accept(#code set_sound_pitch(sound, pitch));
        accept(#code play_sound(sound));
        listen(BLOCK);
        VOLUME :: 0.5;
        expect(tprint("a pitch of %", pitch), listen(BLOCK * 10), FILTERED,
            #code VOLUME * sin(TAU * FREQUENCY * pitch * (index + BLOCK) / RATE));
    }
    print("Pitch\n");
}

check_many_channels :: () {
    open_in_steps();
    defer close_in_steps();
    CHANNELS :: 6;
    level: [CHANNELS] Frame;
    for channel: 0..CHANNELS - 1 {
        samples: [CHANNELS * BLOCK] s16;
        for 0..BLOCK - 1 samples[it * CHANNELS + channel] = 16384;
        sound, error := load_sound_from_wave(wave_of(samples, CHANNELS));
        require(!error && sound.stream.channels == CHANNELS && sound.frame_count == BLOCK, "six channels give % and \"%\"", sound, error);
        accept(#code play_sound(sound));
        heard := listen(BLOCK);
        level[channel] = heard[BLOCK / 2];
        accept(#code unload_sound(sound));
    }
    left, right, center, back_left, back_right := level[0], level[1], level[2], level[4], level[5];
    require(left[0] > 0 && left[1] == 0 && right[1] == left[0] && right[0] == 0, "the front speakers become % and %", left, right);
    require(center[0] > 0 && center[0] == center[1], "the middle speaker becomes %", center);
    require(back_left[0] > back_left[1] && back_right[1] > back_right[0], "the speakers behind become % and %", back_left, back_right);
    too_many: [9] s16;
    _, error := load_sound_from_wave(wave_of(too_many, 9));
    refuse_result(error);
    print("Six channels\n");
}

stream_with :: (sample_size: s64, channels: s64, rate := RATE) -> AudioStream {
    stream, error := load_audio_stream(rate, sample_size, channels);
    require(!error && stream.id && stream.sample_rate == rate && stream.sample_size == sample_size && stream.channels == channels, "a stream gives % and \"%\"", stream, error);
    require(is_audio_stream_valid(stream), "a new stream is not valid");
    return stream;
}

value_of :: (sample: s64, sample_size: s64) -> float64 {
    step := (sample * 7) % 251 - 125;
    return ifx sample_size == 8 then step / 128.0 else step * 250 / 32768.0;
}

block_of :: (sample_size: s64, channels: s64, frames: s64, first: s64) -> [] u8 {
    block := NewArray(frames * channels * sample_size / 8, u8,, temp);
    for 0..frames * channels - 1 {
        value := value_of(first * channels + it, sample_size);
        if sample_size == {
            case 8;  block[it] = cast(u8) (value * 128 + 128);
            case 16; (cast(*s16) block.data)[it] = cast(s16) (value * 32768);
            case 32; (cast(*float32) block.data)[it] = cast(float32) value;
        }
    }
    return block;
}

check_streams :: () {
    open_in_steps();
    defer close_in_steps();
    BUFFER :: PERIOD + 100;
    set_audio_stream_buffer_size_default(BUFFER);
    for sample_size: s64.[8, 16, 32] for channels: 1..2 {
        stream := stream_with(sample_size, channels);
        require(!is_audio_stream_playing(stream) && is_audio_stream_processed(stream), "a new stream plays or is full");
        accept(#code play_audio_stream(stream));
        filled, first := 0, 0;
        for 1..12 {
            while is_audio_stream_processed(stream) {
                accept(#code update_audio_stream(stream, block_of(sample_size, channels, BUFFER, filled), BUFFER));
                filled += BUFFER;
            }
            refuse(#code update_audio_stream(stream, block_of(sample_size, channels, BUFFER, filled), BUFFER));
            expect_sides(tprint("a stream with % bits and % channels", sample_size, channels), listen(BLOCK), EXACT,
                #code value_of((first + index) * channels, sample_size),
                #code value_of((first + index) * channels + channels - 1, sample_size));
            first += BLOCK;
        }
        accept(#code stop_audio_stream(stream));
        expect_silence("a stopped stream");
        accept(#code unload_audio_stream(stream));
        require(!is_audio_stream_valid(stream), "a released stream is valid");
        reset_temporary_storage();
    }

    stream := stream_with(32, 1);
    block := block_of(32, 1, BUFFER, 0);
    accept(#code play_audio_stream(stream));
    accept(#code update_audio_stream(stream, block, 600));
    accept(#code set_audio_stream_volume(stream, 0.5));
    accept(#code set_audio_stream_pan(stream, 1));
    expect_sides("a short block", listen(BLOCK * 2), EXACT, #code 0.0, #code ifx index < 600 then value_of(index, 32) / 2 else 0.0);
    accept(#code update_audio_stream(stream, block, BUFFER));
    listen(BLOCK);
    accept(#code pause_audio_stream(stream));
    require(!is_audio_stream_playing(stream), "a paused stream plays");
    listen(BLOCK);
    expect_silence("a paused stream");
    accept(#code resume_audio_stream(stream));
    require(is_audio_stream_playing(stream), "a resumed stream is silent");
    accept(#code set_audio_stream_pitch(stream, 2));
    listen(BLOCK * 2);
    while is_audio_stream_processed(stream) accept(#code update_audio_stream(stream, block, BUFFER));
    accept(#code pause_audio_stream(stream));
    accept(#code stop_audio_stream(stream));
    accept(#code resume_audio_stream(stream));
    require(!is_audio_stream_playing(stream), "a stream goes on that was stopped during a pause");
    for 1..2 accept(#code update_audio_stream(stream, block, BUFFER));
    expect_silence("a stream that was stopped during a pause");

    refuse(#code update_audio_stream(stream, block, BUFFER + 1));
    refuse(#code update_audio_stream(stream, block, -1));
    refuse(#code update_audio_stream(stream, array_view(block, 0, 100), 26));
    refuse(#code set_audio_stream_volume(stream, 2));
    refuse(#code set_audio_stream_pitch(stream, 0));
    refuse(#code set_audio_stream_pan(stream, FLOAT32_NAN));
    accept(#code unload_audio_stream(stream));
    check_released_stream(stream);

    _, rate := load_audio_stream(0, 16, 1);
    _, size := load_audio_stream(RATE, 24, 1);
    _, none := load_audio_stream(RATE, 16, 0);
    _, three := load_audio_stream(RATE, 16, 3);
    for string.[rate, size, none, three] refuse_result(it);

    sound := ramp_sound(BLOCK);
    refuse(#code update_audio_stream(sound.stream, block, 1), "update_sound");
    accept(#code unload_sound(sound));
    print("Streams\n");
}

check_released_stream :: (stream: AudioStream) {
    sample: [4] u8;
    require(!is_audio_stream_valid(stream) && !is_audio_stream_playing(stream) && !is_audio_stream_processed(stream), "a released stream lives");
    refuse(#code unload_audio_stream(stream));
    refuse(#code update_audio_stream(stream, sample, 1));
    refuse(#code play_audio_stream(stream));
    refuse(#code pause_audio_stream(stream));
    refuse(#code resume_audio_stream(stream));
    refuse(#code stop_audio_stream(stream));
    refuse(#code set_audio_stream_volume(stream, 1));
    refuse(#code set_audio_stream_pitch(stream, 1));
    refuse(#code set_audio_stream_pan(stream, 0));
    refuse(#code set_audio_stream_callback(stream, halve));
    refuse(#code attach_audio_stream_processor(stream, halve));
    refuse(#code detach_audio_stream_processor(stream, halve));
}

check_buffer_sizes :: () {
    open_in_steps();
    defer close_in_steps();
    block: [20000] u8;
    Case :: struct { asked, given: s64; }
    for Case.[.{3000, 3000}, .{100, PERIOD}, .{0, RATE / 30 * 8}, .{-5, RATE / 30 * 8}] {
        set_audio_stream_buffer_size_default(it.asked);
        stream := stream_with(8, 1);
        accept(#code update_audio_stream(stream, block, it.given));
        refuse(#code update_audio_stream(stream, block, it.given + 1));
        accept(#code unload_audio_stream(stream));
    }
    print("Buffer sizes\n");
}

Source :: struct {
    given: s64;
    level: s16;
}

give_steps :: (buffer_data: *void, frames: u32, user_data: *void) {
    source := cast(*Source) user_data;
    samples := cast(*s16) buffer_data;
    for 0..cast(s64) frames - 1 samples[it] = cast(s16) (source.level + (source.given + it) % 1000);
    source.given += frames;
}

halve :: (buffer_data: *void, frames: u32, user_data: *void) {
    samples := cast(*float32) buffer_data;
    for 0..cast(s64) frames * 2 - 1 samples[it] *= 0.5;
}

raise :: (buffer_data: *void, frames: u32, user_data: *void) {
    samples := cast(*float32) buffer_data;
    for 0..cast(s64) frames * 2 - 1 samples[it] += (cast(*float32) user_data).*;
}

check_callbacks_and_processors :: () {
    open_in_steps();
    defer close_in_steps();
    stream := stream_with(16, 1);
    first, second := Source.{level = 1000}, Source.{level = 9000};
    accept(#code set_audio_stream_callback(stream, give_steps, *first));
    accept(#code play_audio_stream(stream));
    given :: (index: s64, level: s64) -> float64 { return (level + index % 1000) / 32768.0; }
    expect("a callback", listen(BLOCK * 3), EXACT, #code given(index, 1000));
    accept(#code set_audio_stream_callback(stream, give_steps, *second));
    expect("another callback", listen(BLOCK), EXACT, #code given(index, 9000));

    amount: float32 = 0.25;
    accept(#code attach_audio_stream_processor(stream, halve));
    accept(#code attach_audio_stream_processor(stream, raise, *amount));
    accept(#code set_audio_stream_volume(stream, 0.5));
    expect("two processors before the volume", listen(BLOCK), EXACT,
        #code (given(index + BLOCK, 9000) / 2 + 0.25) / 2);
    accept(#code detach_audio_stream_processor(stream, halve));
    refuse(#code detach_audio_stream_processor(stream, halve));
    accept(#code attach_audio_stream_processor(stream, halve));
    expect("two processors in the other order", listen(BLOCK), EXACT,
        #code (given(index + BLOCK * 2, 9000) + 0.25) / 4);
    accept(#code detach_audio_stream_processor(stream, halve));
    accept(#code detach_audio_stream_processor(stream, raise));
    refuse(#code attach_audio_stream_processor(stream, null));

    accept(#code set_audio_stream_callback(stream, null));
    require(is_audio_stream_playing(stream), "a stream without its callback stops");
    expect_silence("a stream without its callback");

    sound := ramp_sound(BLOCK * 4);
    accept(#code attach_audio_stream_processor(sound.stream, halve));
    accept(#code play_sound(sound));
    expect("a processor on a sound", listen(BLOCK), EXACT, #code ramp(index) / 2);
    refuse(#code detach_audio_mixed_processor(halve));
    refuse(#code attach_audio_mixed_processor(null));
    print("Callbacks and processors\n");
}

check_without_device :: () {
    _, stream_error := load_audio_stream(RATE, 16, 1);
    _, wave_error := load_sound_from_wave(wave_of(s16.[1, 2, 3]));
    _, alias_error := load_sound_alias(.{});
    for string.[stream_error, wave_error, alias_error] refuse_result(it);
    set_audio_stream_buffer_size_default(0);
    check_released_stream(.{});
    check_released_stream(.{id = 1, sample_rate = RATE, sample_size = 32, channels = 1});
    refuse(#code pause_sound(.{}));
    refuse(#code resume_sound(.{}));
    refuse(#code set_sound_pitch(.{}, 1));
    refuse(#code set_sound_pan(.{}, 0));
    refuse(#code attach_audio_mixed_processor(halve));
    refuse(#code detach_audio_mixed_processor(halve));
    refuse(#code set_master_volume(1));
    require(!is_audio_device_ready() && get_master_volume() == 0, "there is a device before it opens");
    print("No device\n");
}

wait_until_ended :: (sound: Sound) {
    deadline := seconds_since_init() + 10;
    while is_sound_playing(sound) {
        require(seconds_since_init() < deadline, "a sound does not end");
        sleep_milliseconds(1);
    }
}

check_master_volume :: () {
    folder, failure := Temporary.make_temp_dir("mrknlib-control-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    defer Temporary.remove_temp_dir(*folder);
    path := tprint("%/output.raw", folder.path);
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "disk", .OVERRIDE);
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_OUTPUT_FILE", temp_c_string(path), .OVERRIDE);
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_TIMESCALE", "0", .OVERRIDE);
    accept(#code init_audio_device());
    loud: [BLOCK] s16;
    for * loud it.* = 24576;
    sound, error := load_sound_from_wave(wave_of(loud));
    require(!error, error);
    Case :: struct { master: float32; expected: s16; processor: AudioCallback; }
    CASES :: Case.[.{1, 24576, null}, .{0.5, 12288, null}, .{0.5, 6144, halve}, .{1, 32767, raise}];
    amount: float32 = 0.75;
    for CASES {
        accept(#code set_master_volume(it.master));
        require(get_master_volume() == it.master, "the volume of all is %", get_master_volume());
        if it.processor accept(#code attach_audio_mixed_processor(it.processor, *amount));
        accept(#code play_sound(sound));
        wait_until_ended(sound);
        sleep_milliseconds(20);
        if it.processor accept(#code detach_audio_mixed_processor(it.processor));
    }
    close_audio_device();
    bytes, ok := read_entire_file(path);
    require(ok, "there is no recorded sound");
    samples := [] s16.{bytes.count / 2, xx bytes.data};
    for CASES {
        count := 0;
        for sample: samples if sample == it.expected count += 1;
        require(count >= BLOCK * 2, "% samples have the level % at a volume of %", count, it.expected, it.master);
    }
    print("Volume of all\n");
}

main :: () {
    set_trace_log_level(.NONE);
    check_without_device();
    check_sounds();
    check_changed_copies_of_a_sound();
    check_pitch();
    check_many_channels();
    check_streams();
    check_buffer_sizes();
    check_callbacks_and_processors();
    check_without_device();
    check_master_volume();
    print("PASS audio control\n");
}
