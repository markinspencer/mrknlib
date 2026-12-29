#scope_module

Voice :: struct {
    sample: s64;
    data: [] u8;
    end: s64;
    loop_start: s64;
    has_loop: bool;
    place: s64;

    period: u16;
    volume: u8;
    effect: Effect;
    parameter: u8;

    arpeggio: [3] u16;
    arpeggio_step: s64;
    arpeggio_shift: s64;
    target_period: s64;
    slide_speed: s64;
    volume_slide: u8;
    vibrato: u8;
    vibrato_place: s64;
    vibrato_shift: s64;
}

PLACE_BITS :: 10;
