Mixer :: struct {
    rate: s64;
    period: s64;
    volume: float32 = 1;
    voices: [..] *Voice;
    processors: *Processor;

    changes: Mutex;
    left: Condition_Variable;
    busy_with: *void;
    visits: s64;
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
    init(*mixer.left);
    return mixer;
}

halt :: (mixer: *Mixer) {
    changing(mixer);
    mixer.halted = true;
    while mixer.busy_with wait(*mixer.left, *mixer.changes);
}

close :: (mixer: *Mixer) {
    allocator := mixer.voices.allocator;
    for mixer.voices free_voice(it);
    array_free(mixer.voices);
    free_processors(mixer.processors, allocator);
    destroy(*mixer.left);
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

wait_until_left :: (mixer: *Mixer, place: *void) {
    visit := mixer.visits;
    while mixer.busy_with == place && mixer.visits == visit wait(*mixer.left, *mixer.changes);
}

#import "Basic";
#import "Math";
#import "Thread";
resampler :: #import "mrknlib/resampler";
