Procedure :: #type (buffer_data: *void, frames: u32, user_data: *void);

Callback :: struct {
    procedure: Procedure;
    user_data: *void;
}

Processor :: struct {
    using callback: Callback;
    number: s64;
    next: *Processor;
    next_removed: *Processor;
}

set_callback :: (voice: *Voice, callback: Callback) {
    changing(voice.mixer);
    voice.callback = callback;
    wait_for_call(voice.mixer, voice);
}

attach :: (voice: *Voice, callback: Callback) -> bool {
    return attach(voice.mixer, *voice.processors, callback);
}

attach :: (mixer: *Mixer, callback: Callback) -> bool {
    return attach(mixer, *mixer.processors, callback);
}

detach :: (voice: *Voice, procedure: Procedure) -> found: bool {
    return detach(voice.mixer, *voice.processors, procedure);
}

detach :: (mixer: *Mixer, procedure: Procedure) -> found: bool {
    return detach(mixer, *mixer.processors, procedure);
}

#scope_module

run_processors :: (mixer: *Mixer, voice: *Voice, samples: *float32, frames: s64) -> complete: bool {
    processor, complete, newest := begin_first(mixer, voice);
    while processor {
        processor.procedure(samples, cast(u32) frames, processor.user_data);
        processor, complete = begin_next(mixer, voice, processor.number, newest);
    }
    return complete;
}

free_processors :: (first: *Processor, allocator: Allocator) {
    processor := first;
    while processor {
        next := processor.next;
        free(processor, allocator);
        processor = next;
    }
}

#scope_file

begin_first :: (mixer: *Mixer, voice: *Voice) -> *Processor, goes_on: bool, newest: s64 {
    changing(mixer);
    processor, goes_on := begin(mixer, voice, first_processor(mixer, voice));
    return processor, goes_on, mixer.newest_processor;
}

begin_next :: (mixer: *Mixer, voice: *Voice, last: s64, newest: s64) -> *Processor, goes_on: bool {
    changing(mixer);
    next := first_processor(mixer, voice);
    while next && next.number <= last next = next.next;
    if next && next.number > newest next = null;
    processor, goes_on := begin(mixer, voice, next);
    return processor, goes_on;
}

first_processor :: (mixer: *Mixer, voice: *Voice) -> *Processor {
    return ifx voice then voice.processors else mixer.processors;
}

begin :: (mixer: *Mixer, voice: *Voice, processor: *Processor) -> *Processor, goes_on: bool {
    goes_on := ifx voice then still_plays(voice) else !mixer.halted;
    next := ifx goes_on then processor else null;
    begin_call(mixer, next);
    return next, goes_on;
}

attach :: (mixer: *Mixer, list: **Processor, callback: Callback) -> bool {
    processor := New(Processor,, allocator = mixer.voices.allocator);
    if !processor return false;
    processor.callback = callback;
    changing(mixer);
    mixer.newest_processor += 1;
    processor.number = mixer.newest_processor;
    end := list;
    while end.* end = *end.*.next;
    end.* = processor;
    return true;
}

detach :: (mixer: *Mixer, list: **Processor, procedure: Procedure) -> found: bool {
    removed: *Processor;
    {
        changing(mixer);
        link := list;
        while link.* {
            processor := link.*;
            if processor.procedure != procedure {
                link = *processor.next;
                continue;
            }
            link.* = processor.next;
            processor.next_removed = removed;
            removed = processor;
        }
        processor := removed;
        while processor {
            wait_for_call(mixer, processor);
            processor = processor.next_removed;
        }
    }
    found := removed != null;
    while removed {
        next := removed.next_removed;
        free(removed, mixer.voices.allocator);
        removed = next;
    }
    return found;
}
