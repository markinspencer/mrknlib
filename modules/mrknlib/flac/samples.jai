#scope_module

write_samples :: (reader: *Reader, header: Header) {
    reader.block.first_frame = header.first_frame;
    reader.block.frame_count = header.frame_count;
    unused := 32 - reader.sample_bits;
    if reader.channels == 2 {
        samples := reader.block.samples.data;
        left, right := plane(reader, 0, header.frame_count), plane(reader, 1, header.frame_count);
        if header.layout == {
            case .INDEPENDENT; write_pairs(samples, left, right, unused, .INDEPENDENT);
            case .LEFT_SIDE;   write_pairs(samples, left, right, unused, .LEFT_SIDE);
            case .SIDE_RIGHT;  write_pairs(samples, left, right, unused, .SIDE_RIGHT);
            case .MIDDLE_SIDE; write_pairs(samples, left, right, unused, .MIDDLE_SIDE);
        }
        return;
    }
    channels := cast(s64) reader.channels;
    for channel: 0..channels - 1 {
        target := reader.block.samples.data + channel;
        for plane(reader, channel, header.frame_count) target[it_index * channels] = highest_bits(it, unused);
    }
}

#scope_file

write_pairs :: (target: *s16, first: [] s32, second: [] s32, unused: s64, $layout: Channel_Layout) {
    for 0..first.count - 1 {
        a, b := first.data[it], second.data[it];
        left, right := a, b;
        #if layout == .LEFT_SIDE right = a - b;
        #if layout == .SIDE_RIGHT left = a + b;
        #if layout == .MIDDLE_SIDE {
            sum := (a << 1) | (b & 1);
            left = (sum + b) >> 1;
            right = (sum - b) >> 1;
        }
        target[it * 2] = highest_bits(left, unused);
        target[it * 2 + 1] = highest_bits(right, unused);
    }
}

highest_bits :: inline (sample: s32, unused: s64) -> s16 {
    return cast,trunc(s16) ((sample << cast(s32) unused) >> 16);
}
