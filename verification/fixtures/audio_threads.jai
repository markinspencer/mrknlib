#import "Basic";
#import "Atomics";
#import "Thread";
#import "String";
#import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
mixing :: #import "mrknlib/mixer";

ROUNDS :: 2000;
CLOSINGS :: 1000;
FEWEST_MEETINGS :: 100;
MOST_SECONDS_TO_CLOSE :: 1.0;
MOST_BYTES_LEFT :: 2_000_000;
RATE :: 44100;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

expect :: (ok: bool, error: string, place := #caller_location) {
    require(ok && !error, "line %: %", place.line_number, error);
}

live_pages: s64;

pages :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    if #complete mode == {
        case .ALLOCATE; return allocate_pages(size);
        case .FREE;     free_pages(old_memory);
        case .RESIZE;
            memory := allocate_pages(size);
            if old_memory memcpy(memory, old_memory, min(size, old_size));
            free_pages(old_memory);
            return memory;
        case .STARTUP; #through;
        case .SHUTDOWN; #through;
        case .THREAD_START; #through;
        case .THREAD_STOP; #through;
        case .CREATE_HEAP; #through;
        case .DESTROY_HEAP; #through;
        case .IS_THIS_YOURS; #through;
        case .CAPS;
    }
    return null;
}

allocate_pages :: (size: s64) -> *void {
    memory := VirtualAlloc(null, cast(u64) max(size, 1), MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    require(memory != null, "Windows gives no memory for % bytes", size);
    atomic_add(*live_pages, 1);
    return memory;
}

free_pages :: (memory: *void) {
    if !memory return;
    require(xx VirtualFree(memory, 0, MEM_RELEASE), "a page is released twice");
    atomic_add(*live_pages, -1);
}

Work :: struct {
    calls: s64;
    running: bool;
    values: [100] float32;
}

meetings: s64;

take_away :: (work: *Work) {
    met := atomic_read(*work.running);
    if met meetings += 1;
}

hand_back :: (work: *Work) {
    free_pages(work);
}

new_work :: () -> *Work {
    return cast(*Work) allocate_pages(size_of(Work));
}

busy :: (buffer_data: *void, frames: u32, user_data: *void) {
    work := cast(*Work) user_data;
    atomic_write(*work.running, true);
    work.calls += 1;
    text := tprint("call %", work.calls);
    passing := NewArray(3000, s64,, allocator = temp);
    lasting := NewArray(3000, s64);
    for * passing it.* = work.calls + it_index;
    for * lasting it.* = work.calls - it_index;
    for * work.values it.* = cast(float32) (passing[it_index] + lasting[it_index]);
    require(begins_with(text, "call ") && work.values[99] == cast(float32) (2 * work.calls), "memory of a callback is damaged");
    array_free(lasting);
    samples := [] float32.{frames, xx buffer_data};
    for * samples it.* = 0.125;
    atomic_write(*work.running, false);
}

make_stream :: () -> mrknlib.AudioStream {
    stream, error := mrknlib.load_audio_stream(RATE, 32, 1);
    expect(!error, error);
    return stream;
}

playing_stream :: (work: *Work) -> mrknlib.AudioStream {
    stream := make_stream();
    ok, error := mrknlib.set_audio_stream_callback(stream, busy, work);
    expect(ok, error);
    ok, error = mrknlib.play_audio_stream(stream);
    expect(ok, error);
    return stream;
}

wait_for_first_call :: (work: *Work) {
    started := seconds_since_init();
    while !atomic_read(*work.calls) require(seconds_since_init() - started < 10, "a callback never runs");
}

check_meetings :: (name: string) {
    require(meetings >= FEWEST_MEETINGS, "%: only % calls met a running callback", name, meetings);
    print("%: % calls met a running callback\n", name, meetings);
    meetings = 0;
}

check_mixed_processors :: () {
    for 1..ROUNDS {
        work := new_work();
        ok, error := mrknlib.attach_audio_mixed_processor(busy, work);
        expect(ok, error);
        if it % 2 wait_for_first_call(work);
        take_away(work);
        ok, error = mrknlib.detach_audio_mixed_processor(busy);
        expect(ok, error);
        hand_back(work);
        reset_temporary_storage();
    }
    check_meetings("mixed processors");
}

check_stream_processors :: () {
    source := new_work();
    stream := playing_stream(source);
    for 1..ROUNDS {
        first, second := new_work(), new_work();
        ok, error := mrknlib.attach_audio_stream_processor(stream, busy, first);
        expect(ok, error);
        ok, error = mrknlib.attach_audio_stream_processor(stream, busy, second);
        expect(ok, error);
        if it % 2 wait_for_first_call(first);
        take_away(first);
        ok, error = mrknlib.detach_audio_stream_processor(stream, busy);
        expect(ok, error);
        hand_back(first);
        hand_back(second);
        reset_temporary_storage();
    }
    ok, error := mrknlib.unload_audio_stream(stream);
    expect(ok, error);
    hand_back(source);
    check_meetings("stream processors");
}

check_stream_callbacks :: () {
    work := new_work();
    stream := playing_stream(work);
    for 1..ROUNDS {
        next := new_work();
        if it % 2 wait_for_first_call(work);
        take_away(work);
        ok, error := mrknlib.set_audio_stream_callback(stream, busy, next);
        expect(ok, error);
        hand_back(work);
        work = next;
        reset_temporary_storage();
    }
    ok, error := mrknlib.set_audio_stream_callback(stream, null);
    expect(ok, error);
    hand_back(work);
    ok, error = mrknlib.unload_audio_stream(stream);
    expect(ok, error);
    check_meetings("stream callbacks");
}

check_unloading :: () {
    for 1..ROUNDS {
        source, processor := new_work(), new_work();
        stream := playing_stream(source);
        ok, error := mrknlib.attach_audio_stream_processor(stream, busy, processor);
        expect(ok, error);
        if it % 2 wait_for_first_call(source);
        take_away(source);
        ok, error = mrknlib.unload_audio_stream(stream);
        expect(ok, error);
        hand_back(source);
        hand_back(processor);
        reset_temporary_storage();
    }
    check_meetings("unloaded streams");
}

Mix_Thread :: struct {
    mixer: *mixing.Mixer;
    thread: Thread;
    stopped: bool;
}

mix_without_pause :: (thread: *Thread) -> s64 {
    mix := cast(*Mix_Thread) thread.data;
    output: [480 * 2] float32;
    while !atomic_read(*mix.stopped) mixing.mix(mix.mixer, output, 2, 48000);
    return 0;
}

new_samples :: () -> *mixing.Samples {
    samples := New(mixing.Samples);
    samples.* = .{values = NewArray(3000, float32), channels = 1};
    return samples;
}

check_memory_of_voices :: () {
    push_allocator(Allocator.{pages, null});
    mix: Mix_Thread;
    mix.mixer = mixing.open(48000, 480);
    mix.thread.data = *mix;
    require(thread_init(*mix.thread, mix_without_pause), "a thread does not start");
    thread_start(*mix.thread);
    values: [1500] float32;
    for 1..ROUNDS {
        sound := mixing.add_sound(mix.mixer, new_samples(), 44100);
        alias := mixing.add_sound(mix.mixer, sound.next_samples, 44100);
        stream := mixing.add_stream(mix.mixer, 44100, 32, 1, 1000);
        mixing.start(sound);
        mixing.start(alias);
        mixing.start(stream);
        mixing.fill(stream, values.data, values.count / 2);
        mixing.set_pitch(alias, xx (1 + it % 7));
        if it % 3 == 0 while !mixing.frames_played(alias) {}
        require(mixing.replace_start(sound, values), "there is no memory for the samples");
        mixing.start(sound);
        mixing.remove_voice(sound);
        mixing.start(alias);
        if it % 3 == 1 while !mixing.frames_played(alias) {}
        mixing.remove_voice(alias);
        mixing.remove_voice(stream);
    }
    atomic_write(*mix.stopped, true);
    thread_is_done(*mix.thread, -1);
    thread_deinit(*mix.thread);
    mixing.close(mix.mixer);
    require(live_pages == 0, "% blocks of memory stay behind", live_pages);
    print("memory of sounds and streams\n");
}

used_memory :: () -> s64 {
    memory: PROCESS_MEMORY_COUNTERS;
    require(xx K32GetProcessMemoryInfo(GetCurrentProcess(), *memory, size_of(PROCESS_MEMORY_COUNTERS)), "Windows does not tell the used memory");
    return xx memory.PagefileUsage;
}

check_closing :: () {
    settled: s64;
    for 1..CLOSINGS {
        if it == CLOSINGS / 5 settled = used_memory();
        source, processor, mixed := new_work(), new_work(), new_work();
        stream := playing_stream(source);
        ok, error := mrknlib.attach_audio_stream_processor(stream, busy, processor);
        expect(ok, error);
        ok, error = mrknlib.attach_audio_mixed_processor(busy, mixed);
        expect(ok, error);
        if it % 2 wait_for_first_call(source);
        take_away(source);
        mrknlib.close_audio_device();
        hand_back(source);
        hand_back(processor);
        hand_back(mixed);
        require(!mrknlib.is_audio_stream_valid(stream), "a stream outlives its device");
        ok, error = mrknlib.init_audio_device();
        expect(ok, error);
        reset_temporary_storage();
    }
    left := used_memory() - settled;
    require(left < MOST_BYTES_LEFT, "opened and closed devices leave % bytes behind", left);
    check_meetings("closed devices");
}

Gate :: struct {
    entered, opened: bool;
    waited_in_vain: bool;
}

wait_at_gate :: (buffer_data: *void, frames: u32, user_data: *void) {
    gate := cast(*Gate) user_data;
    atomic_write(*gate.entered, true);
    started := seconds_since_init();
    while !atomic_read(*gate.opened) {
        if seconds_since_init() - started > 5 {
            gate.waited_in_vain = true;
            return;
        }
        sleep_milliseconds(1);
    }
}

check_calls_do_not_wait :: () {
    gate: Gate;
    stream, other := make_stream(), make_stream();
    ok, error := mrknlib.set_audio_stream_callback(stream, wait_at_gate, *gate);
    expect(ok, error);
    ok, error = mrknlib.play_audio_stream(stream);
    expect(ok, error);
    while !atomic_read(*gate.entered) sleep_milliseconds(1);

    silence: [64] u8;
    for each: mrknlib.AudioStream.[stream, other] {
        ok, error = mrknlib.set_audio_stream_volume(each, 0.5);    expect(ok, error);
        ok, error = mrknlib.set_audio_stream_pitch(each, 2);       expect(ok, error);
        ok, error = mrknlib.set_audio_stream_pan(each, -1);        expect(ok, error);
        ok, error = mrknlib.pause_audio_stream(each);              expect(ok, error);
        ok, error = mrknlib.resume_audio_stream(each);             expect(ok, error);
        ok, error = mrknlib.stop_audio_stream(each);               expect(ok, error);
        ok, error = mrknlib.play_audio_stream(each);               expect(ok, error);
        ok, error = mrknlib.update_audio_stream(each, silence, 8); expect(ok, error);
        ok, error = mrknlib.attach_audio_stream_processor(each, busy); expect(ok, error);
        require(mrknlib.is_audio_stream_playing(each) && mrknlib.is_audio_stream_processed(each), "a stream does not play");
    }
    ok, error = mrknlib.set_master_volume(0.5);
    expect(ok, error);
    ok, error = mrknlib.set_audio_stream_callback(other, null);
    expect(ok, error);
    ok, error = mrknlib.unload_audio_stream(other);
    expect(ok, error);
    another := make_stream();
    ok, error = mrknlib.unload_audio_stream(another);
    expect(ok, error);
    require(!gate.waited_in_vain, "a call waits for the callback of a stream");
    atomic_write(*gate.opened, true);
    ok, error = mrknlib.unload_audio_stream(stream);
    expect(ok, error);
    require(!gate.waited_in_vain, "a call waits for the callback of a stream");
    print("calls that do not wait\n");
}

Attempts :: struct {
    stream: mrknlib.AudioStream;
    reasons: [4] string;
    done: bool;
}

try_forbidden_calls :: (buffer_data: *void, frames: u32, user_data: *void) {
    attempts := cast(*Attempts) user_data;
    if attempts.done return;
    mrknlib.close_audio_device();
    _, attempts.reasons[0] = mrknlib.unload_audio_stream(attempts.stream);
    _, attempts.reasons[1] = mrknlib.set_audio_stream_callback(attempts.stream, null);
    _, attempts.reasons[2] = mrknlib.detach_audio_stream_processor(attempts.stream, try_forbidden_calls);
    _, attempts.reasons[3] = mrknlib.detach_audio_mixed_processor(try_forbidden_calls);
    atomic_write(*attempts.done, true);
}

check_forbidden_calls :: () {
    attempts: Attempts;
    attempts.stream = make_stream();
    ok, error := mrknlib.attach_audio_stream_processor(attempts.stream, try_forbidden_calls, *attempts);
    expect(ok, error);
    ok, error = mrknlib.play_audio_stream(attempts.stream);
    expect(ok, error);
    while !atomic_read(*attempts.done) sleep_milliseconds(1);
    for attempts.reasons require(contains(it, "callback"), "forbidden call % in a callback gives the reason \"%\"", it_index, it);
    require(mrknlib.is_audio_device_ready(), "a callback closed the device");
    ok, error = mrknlib.unload_audio_stream(attempts.stream);
    expect(ok, error);
    print("refused calls\n");
}

too_slow :: (buffer_data: *void, frames: u32, user_data: *void) {
    sleep_milliseconds(30);
}

check_closing_when_overloaded :: () {
    longest: float64;
    for 1..20 {
        ok, error := mrknlib.attach_audio_mixed_processor(too_slow);
        expect(ok, error);
        sleep_milliseconds(20);
        started := seconds_since_init();
        mrknlib.close_audio_device();
        longest = max(longest, seconds_since_init() - started);
        ok, error = mrknlib.init_audio_device();
        expect(ok, error);
    }
    require(longest < MOST_SECONDS_TO_CLOSE, "closing an overloaded device takes % s", longest);
    print("closing an overloaded device takes at most % ms\n", cast(s64) (longest * 1000));
}

main :: () {
    check_memory_of_voices();
    SDL.SDL_SetHint("SDL_AUDIO_DRIVER", "dummy");
    SDL.SDL_SetHint("SDL_AUDIO_DUMMY_TIMESCALE", "0");
    ok, error := mrknlib.init_audio_device();
    expect(ok, error);
    check_mixed_processors();
    check_stream_processors();
    check_stream_callbacks();
    check_unloading();
    check_closing();
    check_calls_do_not_wait();
    check_forbidden_calls();
    check_closing_when_overloaded();
    mrknlib.close_audio_device();
    print("PASS audio threads\n");
}
