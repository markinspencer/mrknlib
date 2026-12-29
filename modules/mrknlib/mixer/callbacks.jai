Procedure :: #type (buffer_data: *void, frames: u32, user_data: *void);

Callback :: struct {
    procedure: Procedure;
    user_data: *void;
}

Processor :: struct {
    using callback: Callback;
    next: *Processor;
    next_removed: *Processor;
}

set_callback :: (voice: *Voice, callback: Callback) {
    changing(voice.mixer);
    voice.callback = callback;
    wait_until_left(voice.mixer, voice);
}

attach :: (voice: *Voice, callback: Callback) -> bool {
    return attach(voice.mixer, *voice.processors, callback);
}

attach :: (mixer: *Mixer, callback: Callback) -> bool {
    return attach(mixer, *mixer.processors, callback);
}

detach :: (voice: *Voice, procedure: Procedure) -> found: bool {
    return detach(voice.mixer, voice, *voice.processors, procedure);
}

detach :: (mixer: *Mixer, procedure: Procedure) -> found: bool {
    return detach(mixer, mixer, *mixer.processors, procedure);
}

#scope_module

run_processors :: (first: *Processor, samples: *float32, frames: s64) {
    processor := first;
    while processor {
        processor.procedure(samples, cast(u32) frames, processor.user_data);
        processor = processor.next;
    }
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

attach :: (mixer: *Mixer, list: **Processor, callback: Callback) -> bool {
    processor := New(Processor,, allocator = mixer.voices.allocator);
    if !processor return false;
    processor.callback = callback;
    changing(mixer);
    end := list;
    while end.* end = *end.*.next;
    end.* = processor;
    return true;
}

detach :: (mixer: *Mixer, place: *void, list: **Processor, procedure: Procedure) -> found: bool {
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
        if removed wait_until_left(mixer, place);
    }
    found := removed != null;
    while removed {
        next := removed.next_removed;
        free(removed, mixer.voices.allocator);
        removed = next;
    }
    return found;
}
