#import "Basic";
#import "Atomics";
#import "Thread";
#import "String";
#import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
mixing :: #import "mrknlib/mixer";
#load "module_songs.jai";

ROUNDS :: 2000;
CLOSINGS :: 1000;
MOST_SECONDS_FOR_ROUND :: 60;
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

Watchdog :: struct {
    thread: Thread;
    check: string;
    rounds: s64;
}

watchdog: Watchdog;

watch :: (thread: *Thread) -> s64 {
    seen, seconds := 0, 0;
    while true {
        sleep_milliseconds(1000);
        rounds := atomic_read(*watchdog.rounds);
        seconds = ifx rounds == seen then seconds + 1 else 0;
        seen = rounds;
        require(seconds < MOST_SECONDS_FOR_ROUND, "% wait without an end", watchdog.check);
    }
    return 0;
}

run :: (name: string, check: ()) {
    watchdog.check = name;
    atomic_add(*watchdog.rounds, 1);
    check();
    print("%\n", name);
}

open_silent_device :: () {
    SDL.SDL_SetHint("SDL_AUDIO_DRIVER", "dummy");
    SDL.SDL_SetHint("SDL_AUDIO_DUMMY_TIMESCALE", "0");
    ok, error := mrknlib.init_audio_device();
    expect(ok, error);
    driver := to_string(SDL.SDL_GetCurrentAudioDriver());
    require(driver == "dummy", "the output is % instead of silent", driver);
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
    waits_for_end: bool;
    end_is_near: bool;
    values: [100] float32;
}

new_work :: (waits_for_end := false) -> *Work {
    work := cast(*Work) allocate_pages(size_of(Work));
    work.waits_for_end = waits_for_end;
    return work;
}

meet :: (work: *Work) {
    if !work.waits_for_end return;
    while !atomic_read(*work.running) {}
    atomic_write(*work.end_is_near, true);
}

hand_back :: (work: *Work) {
    require(!atomic_read(*work.running), "a callback still runs after the call that takes it away");
    free_pages(work);
    atomic_add(*watchdog.rounds, 1);
}

busy :: (buffer_data: *void, frames: u32, user_data: *void) {
    work := cast(*Work) user_data;
    atomic_write(*work.running, true);
    work.calls += 1;
    if work.waits_for_end while !atomic_read(*work.end_is_near) {}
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

check_mixed_processors :: () {
    for 1..ROUNDS {
        work := new_work(waits_for_end = it % 2 == 1);
        ok, error := mrknlib.attach_audio_mixed_processor(busy, work);
        expect(ok, error);
        meet(work);
        ok, error = mrknlib.detach_audio_mixed_processor(busy);
        expect(ok, error);
        hand_back(work);
        reset_temporary_storage();
    }
}

check_stream_processors :: () {
    source := new_work();
    stream := playing_stream(source);
    for 1..ROUNDS {
        first, second := new_work(waits_for_end = it % 2 == 1), new_work();
        ok, error := mrknlib.attach_audio_stream_processor(stream, busy, first);
        expect(ok, error);
        ok, error = mrknlib.attach_audio_stream_processor(stream, busy, second);
        expect(ok, error);
        meet(first);
        ok, error = mrknlib.detach_audio_stream_processor(stream, busy);
        expect(ok, error);
        hand_back(first);
        hand_back(second);
        reset_temporary_storage();
    }
    ok, error := mrknlib.unload_audio_stream(stream);
    expect(ok, error);
    hand_back(source);
}

check_stream_callbacks :: () {
    work := new_work();
    stream := playing_stream(work);
    for 1..ROUNDS {
        next := new_work(waits_for_end = it % 2 == 1);
        meet(work);
        ok, error := mrknlib.set_audio_stream_callback(stream, busy, next);
        expect(ok, error);
        hand_back(work);
        work = next;
        reset_temporary_storage();
    }
    meet(work);
    ok, error := mrknlib.set_audio_stream_callback(stream, null);
    expect(ok, error);
    hand_back(work);
    ok, error = mrknlib.unload_audio_stream(stream);
    expect(ok, error);
}

check_unloading :: () {
    for 1..ROUNDS {
        source, processor := new_work(waits_for_end = it % 2 == 1), new_work();
        stream := playing_stream(source);
        ok, error := mrknlib.attach_audio_stream_processor(stream, busy, processor);
        expect(ok, error);
        meet(source);
        ok, error = mrknlib.unload_audio_stream(stream);
        expect(ok, error);
        hand_back(source);
        hand_back(processor);
        reset_temporary_storage();
    }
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

start_mixing :: (mix: *Mix_Thread) {
    mix.mixer = mixing.open(48000, 480);
    mix.thread.data = mix;
    require(thread_init(*mix.thread, mix_without_pause), "a thread does not start");
    thread_start(*mix.thread);
}

stop_mixing :: (mix: *Mix_Thread) {
    atomic_write(*mix.stopped, true);
    thread_is_done(*mix.thread, -1);
    thread_deinit(*mix.thread);
    mixing.close(mix.mixer);
}

new_samples :: () -> *mixing.Samples {
    samples := New(mixing.Samples);
    samples.* = .{values = NewArray(3000, float32), channels = 1};
    return samples;
}

check_memory_of_voices :: () {
    push_allocator(Allocator.{pages, null});
    mix: Mix_Thread;
    start_mixing(*mix);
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
    stop_mixing(*mix);
    require(live_pages == 0, "% blocks of memory stay behind", live_pages);
}

Slow :: struct {
    voice: *mixing.Voice;
    calls: s64;
}

give_until_changed :: (buffer_data: *void, frames: u32, user_data: *void) {
    slow := cast(*Slow) user_data;
    atomic_add(*slow.calls, 1);
    voice := slow.voice;
    while mixing.is_playing(voice) && voice.callback.user_data == slow && !voice.mixer.halted sleep_milliseconds(1);
}

start_slow_voice :: (mix: *Mix_Thread, slow: *Slow, processor: mixing.Callback = .{}) {
    MOST_PITCH :: 1000;
    start_mixing(mix);
    slow.voice = mixing.add_stream(mix.mixer, 48000, 32, 1, 480);
    mixing.set_pitch(slow.voice, MOST_PITCH);
    mixing.set_callback(slow.voice, .{give_until_changed, slow});
    if processor.procedure mixing.attach(slow.voice, processor);
    mixing.start(slow.voice);
    while !atomic_read(*slow.calls) sleep_milliseconds(1);
}

check_only_the_running_call_ends :: () {
    {
        mix: Mix_Thread;
        slow: Slow;
        start_slow_voice(*mix, *slow);
        mixing.stop(slow.voice);
        mixing.remove_voice(slow.voice);
        require(slow.calls == 1, "% calls begin after a stop", slow.calls - 1);
        stop_mixing(*mix);
    }
    {
        mix: Mix_Thread;
        slow: Slow;
        start_slow_voice(*mix, *slow);
        mixing.remove_voice(slow.voice);
        require(slow.calls == 1, "% calls begin while a voice is removed", slow.calls - 1);
        stop_mixing(*mix);
    }
    {
        mix: Mix_Thread;
        slow: Slow;
        start_slow_voice(*mix, *slow);
        mixing.halt(mix.mixer);
        stop_mixing(*mix);
        require(slow.calls == 1, "% calls begin after a halt", slow.calls - 1);
    }
    {
        mix: Mix_Thread;
        slow: Slow;
        gate: Gate;
        work := new_work();
        start_slow_voice(*mix, *slow, .{busy, work});
        mixing.set_callback(slow.voice, .{wait_at_gate, *gate});
        require(slow.calls == 1, "% calls begin after another callback is set", slow.calls - 1);
        while !atomic_read(*gate.entered) sleep_milliseconds(1);
        mixing.detach(slow.voice, busy);
        hand_back(work);
        require(!gate.waited_in_vain, "a change of the callback or a detach waits for the next callback");
        atomic_write(*gate.opened, true);
        stop_mixing(*mix);
    }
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
        source, processor, mixed := new_work(waits_for_end = it % 2 == 1), new_work(), new_work();
        stream := playing_stream(source);
        ok, error := mrknlib.attach_audio_stream_processor(stream, busy, processor);
        expect(ok, error);
        ok, error = mrknlib.attach_audio_mixed_processor(busy, mixed);
        expect(ok, error);
        meet(source);
        mrknlib.close_audio_device();
        hand_back(source);
        hand_back(processor);
        hand_back(mixed);
        require(!mrknlib.is_audio_stream_valid(stream), "a stream outlives its device");
        open_silent_device();
        reset_temporary_storage();
    }
    left := used_memory() - settled;
    require(left < MOST_BYTES_LEFT, "opened and closed devices leave % bytes behind", left);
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

    work := new_work();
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
        ok, error = mrknlib.attach_audio_stream_processor(each, busy, work); expect(ok, error);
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
    hand_back(work);
}

Attempts :: struct {
    stream: mrknlib.AudioStream;
    reasons: [8] string;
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
    _, attempts.reasons[4] = mrknlib.unload_audio_stream(.{});
    _, attempts.reasons[5] = mrknlib.set_audio_stream_callback(.{}, null);
    _, attempts.reasons[6] = mrknlib.detach_audio_stream_processor(.{}, try_forbidden_calls);
    _, attempts.reasons[7] = mrknlib.unload_sound(.{});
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
}

check_fast_music :: () {
    UPDATES :: 20;
    BUFFER :: 100_000;
    FASTEST :: 1000;
    mrknlib.set_audio_stream_buffer_size_default(BUFFER);
    defer mrknlib.set_audio_stream_buffer_size_default(0);
    held := Instrument.{samples = .[.{data = sine_wave(800, 8), loop = .FORWARD, loop_start = 0, loop_end = 800}]};
    song := Song.{
        channels = 8,
        patterns = .["C-3 1 .. ...|E-3 1 .. ...|G-3 1 .. ...|C-4 1 .. ...|E-4 1 .. ...|G-4 1 .. ...|C-5 1 .. ...|E-5 1 .. ..."],
        instruments = .[held]
    };
    music, error := mrknlib.load_music_stream_from_memory(".xm", xm_file(song));
    expect(!error, error);
    ok: bool;
    ok, error = mrknlib.set_music_pitch(music, FASTEST);
    expect(ok, error);
    ok, error = mrknlib.play_music_stream(music);
    expect(ok, error);
    for 1..UPDATES {
        ok, error = mrknlib.update_music_stream(music);
        expect(ok, error);
        sleep_milliseconds(5);
    }
    ok, error = mrknlib.unload_music_stream(music);
    expect(ok, error);
}

slow_calls: s64;

too_slow :: (buffer_data: *void, frames: u32, user_data: *void) {
    atomic_add(*slow_calls, 1);
    sleep_milliseconds(30);
}

check_closing_when_overloaded :: () {
    MOST_CALLS_WHILE_CLOSING :: 2;
    for 1..20 {
        slow_calls = 0;
        ok, error := mrknlib.attach_audio_mixed_processor(too_slow);
        expect(ok, error);
        while !atomic_read(*slow_calls) sleep_milliseconds(1);
        before := atomic_read(*slow_calls);
        mrknlib.close_audio_device();
        during := slow_calls - before;
        require(during <= MOST_CALLS_WHILE_CLOSING, "% calls begin while an overloaded device closes", during);
        open_silent_device();
    }
}

main :: () {
    require(thread_init(*watchdog.thread, watch), "a thread does not start");
    thread_start(*watchdog.thread);
    run("memory of sounds and streams", check_memory_of_voices);
    run("only the running call ends", check_only_the_running_call_ends);
    open_silent_device();
    run("mixed processors", check_mixed_processors);
    run("stream processors", check_stream_processors);
    run("stream callbacks", check_stream_callbacks);
    run("unloaded streams", check_unloading);
    run("closed devices", check_closing);
    run("calls that do not wait", check_calls_do_not_wait);
    run("refused calls", check_forbidden_calls);
    run("music that ends faster than it is read", check_fast_music);
    run("an overloaded device closes", check_closing_when_overloaded);
    mrknlib.close_audio_device();
    print("PASS audio threads\n");
}
