#scope_module

FINE_STEPS :: 8;

period_at :: (place: s64) -> u16 {
    index := place / FINE_STEPS;
    if index >= PERIODS.count - 1 return 0;
    first := cast(s64) PERIODS[index];
    step := (first - PERIODS[index + 1]) / FINE_STEPS;
    return xx (first - step * (place % FINE_STEPS));
}

place_of :: (period: s64) -> s64 {
    index := 0;
    while index < PERIODS.count - 1 && period < PERIODS[index + 1] index += 1;
    for index * FINE_STEPS..(index + 1) * FINE_STEPS if period >= period_at(it) return it;
    return 0;
}

LAST_PLACE :: PERIODS.count * FINE_STEPS - 1;

#scope_file

PERIODS :: u16.[
    27392, 25856, 24384, 23040, 21696, 20480, 19328, 18240, 17216, 16256, 15360, 14496,
    13696, 12928, 12192, 11520, 10848, 10240,  9664,  9120,  8606,  8128,  7680,  7248,
     6848,  6464,  6096,  5760,  5424,  5120,  4832,  4560,  4304,  4064,  3840,  3624,
     3424,  3232,  3048,  2880,  2712,  2560,  2416,  2280,  2152,  2032,  1920,  1812,
     1712,  1616,  1524,  1440,  1356,  1280,  1208,  1140,  1076,  1016,   960,   906,
      856,   808,   762,   720,   678,   640,   604,   570,   538,   508,   480,   453,
      428,   404,   381,   360,   339,   320,   302,   285,   269,   254,   240,   226,
      214,   202,   190,   180,   170,   160,   151,   143,   135,   127,   120,   113,
      107,   101,    95,    90,    85,    80,    75,    71,    67,    63,    60,    56,
       53,    50,    47,    45,    42,    40,    37,    35,    33,    31,    30,    28,
       27,    25,    24,    22,    21,    20,    19,    18,    17,    16,    15,    14,
       13,    13,    12,    11,    11,    10,     9,     9,     8,     8,     7,     7
];
