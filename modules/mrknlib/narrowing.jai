#scope_module

to_s32 :: (value: s64) -> s32 {
    return cast(s32) clamp(value, Math.S32_MIN, Math.S32_MAX);
}

#scope_file

#import "Basic";
Math :: #import "Math";
