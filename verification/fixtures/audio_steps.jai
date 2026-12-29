#import "Basic";
#import "Math";
#import "String";
#import "Thread";
#import "mrknlib";
SDL :: #import "Extensions/SDL3";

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

wave_of :: (samples: [] s16, channels := 1, rate := RATE) -> Wave {
    return .{
        frame_count = cast(u32) (samples.count / channels),
        sample_rate = cast(u32) rate,
        sample_size = 16,
        channels = cast(u32) channels,
        data = .{samples.count * size_of(s16), xx samples.data}
    };
}
