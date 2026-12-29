Mixer :: struct {
    rate: s64;
    period: s64;
    volume: float32 = 1;
    voices: [..] *Voice;
    processors: *Processor;
    newest_processor: s64;

    changes: Mutex;
    progress: Condition_Variable;
    visiting: *Voice;
    calling: *void;
    calls: s64;
    halted: bool;

    sum: [CHUNK * SPEAKERS] float32;
    scratch: [CHUNK * SPEAKERS] float32;
}

open :: (rate: s64, period: s64) -> *Mixer {
    mixer := New(Mixer);
    if !mixer return null;
    mixer.rate = rate;
    mixer.period = period;
    mixer.voices.allocator = context.allocator;
    init(*mixer.changes);
    init(*mixer.progress);
    return mixer;
}

output_format :: (mixer: *Mixer) -> rate: s64, period: s64 {
    changing(mixer);
    return mixer.rate, mixer.period;
}

set_volume :: (mixer: *Mixer, volume: float32) {
    changing(mixer);
    mixer.volume = volume;
}

get_volume :: (mixer: *Mixer) -> float32 {
    changing(mixer);
    return mixer.volume;
}

halt :: (mixer: *Mixer) {
    changing(mixer);
    mixer.halted = true;
}

close :: (mixer: *Mixer) {
    allocator := mixer.voices.allocator;
    for mixer.voices free_voice(it);
    array_free(mixer.voices);
    free_processors(mixer.processors, allocator);
    destroy(*mixer.progress);
    destroy(*mixer.changes);
    free(mixer, allocator);
}

#load "voices.jai";
#load "samples.jai";
#load "buffers.jai";
#load "callbacks.jai";
#load "runs.jai";
#load "mixing.jai";

#scope_module

CHUNK :: 512;
SPEAKERS :: 2;

changing :: (mixer: *Mixer) #expand {
    lock(*mixer.changes);
    `defer unlock(*mixer.changes);
}

begin_call :: (mixer: *Mixer, owner: *void) {
    mixer.calling = owner;
    mixer.calls += 1;
    wake_all(*mixer.progress);
}

end_call :: (mixer: *Mixer) {
    begin_call(mixer, null);
}

wait_for_call :: (mixer: *Mixer, owner: *void) {
    call := mixer.calls;
    while mixer.calling == owner && mixer.calls == call wait(*mixer.progress, *mixer.changes);
}

#import "Basic";
#import "Math";
#import "Thread";
resampler :: #import "mrknlib/resampler";
