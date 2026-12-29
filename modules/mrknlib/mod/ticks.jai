#scope_module

run_tick :: (voice: *Voice) {
    if voice.effect == {
        case .ARPEGGIO;
            if !voice.parameter return;
            voice.arpeggio_shift = cast(s64) voice.period - voice.arpeggio[voice.arpeggio_step];
            voice.arpeggio_step = (voice.arpeggio_step + 1) % 3;
        case .SLIDE_UP;
            if !voice.period return;
            voice.period -= voice.parameter;
            if voice.period < LOWEST_PERIOD || voice.period > HIGHEST_PERIOD voice.period = LOWEST_PERIOD;
        case .SLIDE_DOWN;
            if voice.period voice.period = min(voice.period + voice.parameter, HIGHEST_PERIOD);
        case .SLIDE_TO_NOTE;
            slide_to_note(voice);
        case .SLIDE_AND_VOLUME;
            slide_to_note(voice);
            slide_volume(voice, 63);
        case .VIBRATO;
            shake_period(voice);
        case .VIBRATO_AND_VOLUME;
            shake_period(voice);
            slide_volume(voice, 64);
        case .VOLUME_SLIDE;
            slide_volume(voice, 64);
        case .EXTENDED;
            CUT :: 0xc;
            if voice.parameter >> 4 != CUT return;
            if voice.parameter & 0xf voice.parameter -= 1;
            if !(voice.parameter & 0xf) voice.volume = 0;
    }
}

#scope_file

#import "Basic";

LOWEST_PERIOD :: 113;
HIGHEST_PERIOD :: 20000;

HALF_WAVE :: u8.[
      0,  24,  49,  74,  97, 120, 141, 161, 180, 197, 212, 224, 235, 244, 250, 253,
    255, 253, 250, 244, 235, 224, 212, 197, 180, 161, 141, 120,  97,  74,  49,  24
];

slide_to_note :: (voice: *Voice) {
    period := cast(s64) voice.period;
    target := voice.target_period;
    if !period || !target || period == target return;
    if period > target period = max(period - voice.slide_speed, target);
    else               period = min(period + voice.slide_speed, target);
    voice.period = xx period;
    if period == target voice.target_period = 0;
}

slide_volume :: (voice: *Voice, loudest: u8) {
    up := voice.volume_slide >> 4;
    if up {
        voice.volume = min(voice.volume + up, loudest);
        return;
    }
    voice.volume -= voice.volume_slide;
    if voice.volume > loudest voice.volume = 0;
}

shake_period :: (voice: *Voice) {
    depth := cast(s64) (voice.vibrato & 0xf);
    voice.vibrato_shift = (depth * HALF_WAVE[voice.vibrato_place % HALF_WAVE.count]) >> 7;
    if voice.vibrato_place >= HALF_WAVE.count voice.vibrato_shift = -voice.vibrato_shift;
    voice.vibrato_place = (voice.vibrato_place + (voice.vibrato >> 4)) % (HALF_WAVE.count * 2);
}
