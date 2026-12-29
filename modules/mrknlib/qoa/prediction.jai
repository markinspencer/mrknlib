#scope_module

State :: struct {
    history: [4] s32;
    weights: [4] s32;
}

RESIDUALS :: s32.[
       1,    -1,    3,    -3,    5,    -5,     7,     -7,
       5,    -5,   18,   -18,   32,   -32,    49,    -49,
      16,   -16,   53,   -53,   95,   -95,   147,   -147,
      34,   -34,  113,  -113,  203,  -203,   315,   -315,
      63,   -63,  210,  -210,  378,  -378,   588,   -588,
     104,  -104,  345,  -345,  621,  -621,   966,   -966,
     158,  -158,  528,  -528,  950,  -950,  1477,  -1477,
     228,  -228,  760,  -760, 1368, -1368,  2128,  -2128,
     316,  -316, 1053, -1053, 1895, -1895,  2947,  -2947,
     422,  -422, 1405, -1405, 2529, -2529,  3934,  -3934,
     548,  -548, 1828, -1828, 3290, -3290,  5117,  -5117,
     696,  -696, 2320, -2320, 4176, -4176,  6496,  -6496,
     868,  -868, 2893, -2893, 5207, -5207,  8099,  -8099,
    1064, -1064, 3548, -3548, 6386, -6386,  9933,  -9933,
    1286, -1286, 4288, -4288, 7718, -7718, 12005, -12005,
    1536, -1536, 5120, -5120, 9216, -9216, 14336, -14336,
];

predict :: inline (state: *State) -> s32 {
    return (state.weights[0] * state.history[0] + state.weights[1] * state.history[1] +
            state.weights[2] * state.history[2] + state.weights[3] * state.history[3]) >> 13;
}

update :: inline (state: *State, sample: s32, residual: s32) {
    using state;
    delta := residual >> 4;
    weights[0] += ifx history[0] < 0 then -delta else delta;
    weights[1] += ifx history[1] < 0 then -delta else delta;
    weights[2] += ifx history[2] < 0 then -delta else delta;
    weights[3] += ifx history[3] < 0 then -delta else delta;
    history[0] = history[1];
    history[1] = history[2];
    history[2] = history[3];
    history[3] = sample;
}

to_sample :: inline (value: s32) -> s32 {
    if value < -32768 return -32768;
    if value > 32767 return 32767;
    return value;
}
