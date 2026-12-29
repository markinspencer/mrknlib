#scope_module

mix_voices :: (reader: *Reader, samples: [] s16) {
    done := 0;
    while done < samples.count {
        sums: [BLOCK] s32;
        block := array_view(samples, done, min(samples.count - done, BLOCK));
        for * reader.voices {
            is_right := it_index % 4 == 1 || it_index % 4 == 2;
            mix_voice(it, sums.data + ifx is_right then 1 else 0, block.count / 2);
        }
        write_block(reader, block, sums);
        done += block.count;
    }
}

#scope_file

#import "Basic";
#import "Math";

BLOCK :: 512;
CLOCK :: 3546894 / SAMPLE_RATE;

mix_voice :: (voice: *Voice, sums: *s32, frames: s64) {
    if !voice.period return;
    period := voice.period - voice.arpeggio_shift - voice.vibrato_shift;
    step := ifx period > 0 && period <= S16_MAX then (CLOCK << PLACE_BITS) / period else 0;
    place := voice.place;
    for 0..frames - 1 {
        place += step;
        if place >> PLACE_BITS >= voice.end {
            if voice.has_loop {
                place = (voice.loop_start << PLACE_BITS) + place % (voice.end << PLACE_BITS);
            } else {
                place = 0;
                voice.end = 0;
            }
        }
        index := place >> PLACE_BITS;
        if index < voice.data.count sums[it * 2] += cast,no_check(s8) voice.data[index] * cast(s32) voice.volume;
    }
    voice.place = place;
}

write_block :: (reader: *Reader, samples: [] s16, sums: [] s32) {
    for 0..samples.count / 2 - 1 {
        left := sums[it * 2];
        right := sums[it * 2 + 1];
        smooth_left := (left + reader.last_left) >> 1;
        smooth_right := (right + reader.last_right) >> 1;
        reader.last_left = cast,trunc(s16) left;
        reader.last_right = cast,trunc(s16) right;
        smooth_left += smooth_right >> 1;
        smooth_right += smooth_left >> 1;
        samples[it * 2] = cast(s16) clamp(smooth_left, S16_MIN, S16_MAX);
        samples[it * 2 + 1] = cast(s16) clamp(smooth_right, S16_MIN, S16_MAX);
    }
}
