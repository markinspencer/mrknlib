#scope_module

Mip_Level :: struct {
    pixels: *u8;
    width, height, stride: s64;
}

mip_level_count :: (width: u32, height: u32) -> u32 {
    longest := max(width, height);
    levels: u32 = 1;
    while longest > 1 {
        longest >>= 1;
        levels += 1;
    }
    return levels;
}

build_mip_level :: (source: Mip_Level, target: Mip_Level, channels := 4) {
    for y: 0..target.height - 1 {
        top, bottom := y * source.height / target.height, (y + 1) * source.height / target.height;
        for x: 0..target.width - 1 {
            left, right := x * source.width / target.width, (x + 1) * source.width / target.width;
            count := (right - left) * (bottom - top);
            sum: [4] u32;
            for sy: top..bottom - 1 {
                for sx: left..right - 1 {
                    pixel := source.pixels + sy * source.stride + sx * channels;
                    for c: 0..channels - 1 sum[c] += pixel[c];
                }
            }
            output := target.pixels + y * target.stride + x * channels;
            for c: 0..channels - 1 output[c] = cast(u8) ((sum[c] + count / 2) / count);
        }
    }
}

build_float_mip_level :: (source: Mip_Level, target: Mip_Level) {
    Pixel :: [4] Half.Float16;
    for y: 0..target.height - 1 {
        top, bottom := y * source.height / target.height, (y + 1) * source.height / target.height;
        for x: 0..target.width - 1 {
            left, right := x * source.width / target.width, (x + 1) * source.width / target.width;
            sum: [4] float64;
            for sy: top..bottom - 1 for sx: left..right - 1 {
                color := cast(*Pixel) (source.pixels + sy * source.stride + sx * size_of(Pixel));
                for *channel, c: sum channel.* += ifx c == 3 then min(color.*[c], 1) else color.*[c];
            }
            count := cast(float64) ((right - left) * (bottom - top));
            output := cast(*Pixel) (target.pixels + y * target.stride + x * size_of(Pixel));
            for channel, c: sum output.*[c] = Half.float32_to_float16(cast(float32) (channel / count));
        }
    }
}

#scope_file

#import "Basic";
Half :: #import "Float16";
