#scope_module

decode_fixed :: (bits: *Bits, samples: [] s32, sample_bits: s64, order: s64) -> bool {
    if order >= FIXED_COEFFICIENTS.count || order > samples.count return false;
    if !take_samples(bits, array_view(samples, 0, order), sample_bits) return false;
    if !take_residuals(bits, samples, order) return false;
    coefficients := FIXED_COEFFICIENTS[order];
    if order predict(samples, order, coefficients.data, 0, 4, s32);
    return true;
}

decode_linear :: (bits: *Bits, samples: [] s32, sample_bits: s64, order: s64) -> bool {
    if order > samples.count || !take_samples(bits, array_view(samples, 0, order), sample_bits) return false;
    precision, _ := take(bits, 4);
    precision += 1;
    shift, ok := take_signed(bits, 5);
    if !ok || precision == 16 || shift < 0 return false;
    coefficients: [MOST_ORDER] s32;
    if !take_samples(bits, array_view(coefficients, 0, order), precision) return false;
    if !take_residuals(bits, samples, order) return false;

    if sample_bits + precision + bits_in(order) <= 32 predict_with(samples, order, coefficients.data, shift, s32);
    else predict_with(samples, order, coefficients.data, shift, s64);
    return true;
}

#scope_file

FIXED_COEFFICIENTS :: [4] s32.[
    s32.[0, 0, 0, 0], s32.[1, 0, 0, 0], s32.[2, -1, 0, 0], s32.[3, -3, 1, 0], s32.[4, -6, 4, -1],
];

bits_in :: (value: s64) -> s64 {
    return 64 - leading_zeros(cast(u64) value);
}

predict_with :: (samples: [] s32, order: s64, coefficients: *s32, shift: s64, $Sum: Type) {
    if order <= 4 predict(samples, order, coefficients, shift, 4, Sum);
    else if order <= 8 predict(samples, order, coefficients, shift, 8, Sum);
    else if order <= 12 predict(samples, order, coefficients, shift, 12, Sum);
    else predict(samples, order, coefficients, shift, MOST_ORDER, Sum);
}

predict :: (samples: [] s32, order: s64, coefficients: *s32, shift: s64, $taps: s64, $Sum: Type) {
    newest := samples[order - 1];
    for index: order..samples.count - 1 {
        next := samples.data + index;
        sum: Sum;
        for 1..taps - 1 sum += cast(Sum) coefficients[it] * cast(Sum) (next - 1 - it).*;
        sum += cast(Sum) coefficients[0] * cast(Sum) newest;
        newest = next.* + cast,trunc(s32) (sum >> shift);
        next.* = newest;
    }
}

#import "Basic";
