Usage :: struct {
    key: m.KeyboardKey;
    scancode: u32;
}

KEYBOARD_USAGES :: Usage.[
    .{.A, 4}, .{.B, 5}, .{.C, 6}, .{.D, 7}, .{.E, 8}, .{.F, 9}, .{.G, 10}, .{.H, 11}, .{.I, 12},
    .{.J, 13}, .{.K, 14}, .{.L, 15}, .{.M, 16}, .{.N, 17}, .{.O, 18}, .{.P, 19}, .{.Q, 20}, .{.R, 21},
    .{.S, 22}, .{.T, 23}, .{.U, 24}, .{.V, 25}, .{.W, 26}, .{.X, 27}, .{.Y, 28}, .{.Z, 29},
    .{.ONE, 30}, .{.TWO, 31}, .{.THREE, 32}, .{.FOUR, 33}, .{.FIVE, 34}, .{.SIX, 35}, .{.SEVEN, 36}, .{.EIGHT, 37}, .{.NINE, 38}, .{.ZERO, 39},
    .{.ENTER, 40}, .{.ESCAPE, 41}, .{.BACKSPACE, 42}, .{.TAB, 43}, .{.SPACE, 44},
    .{.MINUS, 45}, .{.EQUAL, 46}, .{.LEFT_BRACKET, 47}, .{.RIGHT_BRACKET, 48}, .{.BACKSLASH, 49},
    .{.SEMICOLON, 51}, .{.APOSTROPHE, 52}, .{.GRAVE, 53}, .{.COMMA, 54}, .{.PERIOD, 55}, .{.SLASH, 56}, .{.CAPS_LOCK, 57},
    .{.F1, 58}, .{.F2, 59}, .{.F3, 60}, .{.F4, 61}, .{.F5, 62}, .{.F6, 63},
    .{.F7, 64}, .{.F8, 65}, .{.F9, 66}, .{.F10, 67}, .{.F11, 68}, .{.F12, 69},
    .{.PRINT_SCREEN, 70}, .{.SCROLL_LOCK, 71}, .{.PAUSE, 72},
    .{.INSERT, 73}, .{.HOME, 74}, .{.PAGE_UP, 75}, .{.DELETE, 76}, .{.END, 77}, .{.PAGE_DOWN, 78},
    .{.RIGHT, 79}, .{.LEFT, 80}, .{.DOWN, 81}, .{.UP, 82},
    .{.NUM_LOCK, 83}, .{.KP_DIVIDE, 84}, .{.KP_MULTIPLY, 85}, .{.KP_SUBTRACT, 86}, .{.KP_ADD, 87}, .{.KP_ENTER, 88},
    .{.KP_1, 89}, .{.KP_2, 90}, .{.KP_3, 91}, .{.KP_4, 92}, .{.KP_5, 93}, .{.KP_6, 94}, .{.KP_7, 95}, .{.KP_8, 96}, .{.KP_9, 97},
    .{.KP_0, 98}, .{.KP_DECIMAL, 99}, .{.KB_MENU, 101}, .{.KP_EQUAL, 103}, .{.MENU, 118}, .{.VOLUME_UP, 128}, .{.VOLUME_DOWN, 129},
    .{.LEFT_CONTROL, 224}, .{.LEFT_SHIFT, 225}, .{.LEFT_ALT, 226}, .{.LEFT_SUPER, 227},
    .{.RIGHT_CONTROL, 228}, .{.RIGHT_SHIFT, 229}, .{.RIGHT_ALT, 230}, .{.RIGHT_SUPER, 231},
    .{.BACK, 282},
];

usage_of :: (key: m.KeyboardKey) -> u32 {
    for KEYBOARD_USAGES if it.key == key return it.scancode;
    check(false, "key % has no known usage", key);
    return 0;
}
