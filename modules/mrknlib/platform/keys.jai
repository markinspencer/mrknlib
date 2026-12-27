KeyboardKey :: enum s32 {
    NULL :: 0;
    BACK :: 4; MENU;
    VOLUME_UP :: 24; VOLUME_DOWN;
    SPACE :: 32;
    APOSTROPHE :: 39;
    COMMA :: 44; MINUS; PERIOD; SLASH;
    ZERO; ONE; TWO; THREE; FOUR; FIVE; SIX; SEVEN; EIGHT; NINE;
    SEMICOLON :: 59;
    EQUAL :: 61;
    A :: 65; B; C; D; E; F; G; H; I; J; K; L; M;
    N; O; P; Q; R; S; T; U; V; W; X; Y; Z;
    LEFT_BRACKET; BACKSLASH; RIGHT_BRACKET;
    GRAVE :: 96;
    ESCAPE :: 256; ENTER; TAB; BACKSPACE; INSERT; DELETE;
    RIGHT; LEFT; DOWN; UP; PAGE_UP; PAGE_DOWN; HOME; END;
    CAPS_LOCK :: 280; SCROLL_LOCK; NUM_LOCK; PRINT_SCREEN; PAUSE;
    F1 :: 290; F2; F3; F4; F5; F6; F7; F8; F9; F10; F11; F12;
    KP_0 :: 320; KP_1; KP_2; KP_3; KP_4; KP_5; KP_6; KP_7; KP_8; KP_9;
    KP_DECIMAL; KP_DIVIDE; KP_MULTIPLY; KP_SUBTRACT; KP_ADD; KP_ENTER; KP_EQUAL;
    LEFT_SHIFT :: 340; LEFT_CONTROL; LEFT_ALT; LEFT_SUPER;
    RIGHT_SHIFT; RIGHT_CONTROL; RIGHT_ALT; RIGHT_SUPER; KB_MENU;
}

KEY_COUNT :: cast(s64) KeyboardKey.KB_MENU + 1;

MouseButton :: enum u8 {
    LEFT; RIGHT; MIDDLE; SIDE; EXTRA; FORWARD; BACK;
}

MOUSE_BUTTON_COUNT :: cast(s64) MouseButton.BACK + 1;

key_from_scancode :: (scancode: SDL_Scancode) -> KeyboardKey {
    index := cast(u32) scancode;
    return ifx index < KEYS.count then KEYS[index] else .NULL;
}

scancode_from_key :: (key: KeyboardKey) -> SDL_Scancode {
    if key != .NULL for KEYS if it == key return cast(SDL_Scancode) it_index;
    return SDL_SCANCODE_UNKNOWN;
}

mouse_button :: (sdl_button: u8) -> MouseButton, bool {
    if sdl_button == {
        case SDL_BUTTON_LEFT;   return .LEFT, true;
        case SDL_BUTTON_RIGHT;  return .RIGHT, true;
        case SDL_BUTTON_MIDDLE; return .MIDDLE, true;
        case SDL_BUTTON_X1;     return .SIDE, true;
        case SDL_BUTTON_X2;     return .EXTRA, true;
    }
    return .LEFT, false;
}

#scope_file

#import "Extensions/SDL3";

KEYS := #run key_table();

key_table :: () -> [SDL_SCANCODE_COUNT] KeyboardKey {
    keys: [SDL_SCANCODE_COUNT] KeyboardKey;
    place :: (scancode: SDL_Scancode, key: KeyboardKey, count := 1) #expand {
        for 0..count - 1 keys[cast(s64) scancode + it] = cast(KeyboardKey) (cast(s64) key + it);
    }
    place(SDL_SCANCODE_A, .A, 26);
    place(SDL_SCANCODE_0, .ZERO);
    place(SDL_SCANCODE_1, .ONE, 9);
    place(SDL_SCANCODE_F1, .F1, 12);
    place(SDL_SCANCODE_KP_0, .KP_0);
    place(SDL_SCANCODE_KP_1, .KP_1, 9);

    place(SDL_SCANCODE_SPACE, .SPACE);
    place(SDL_SCANCODE_APOSTROPHE, .APOSTROPHE);
    place(SDL_SCANCODE_COMMA, .COMMA);
    place(SDL_SCANCODE_MINUS, .MINUS);
    place(SDL_SCANCODE_PERIOD, .PERIOD);
    place(SDL_SCANCODE_SLASH, .SLASH);
    place(SDL_SCANCODE_SEMICOLON, .SEMICOLON);
    place(SDL_SCANCODE_EQUALS, .EQUAL);
    place(SDL_SCANCODE_LEFTBRACKET, .LEFT_BRACKET);
    place(SDL_SCANCODE_BACKSLASH, .BACKSLASH);
    place(SDL_SCANCODE_RIGHTBRACKET, .RIGHT_BRACKET);
    place(SDL_SCANCODE_GRAVE, .GRAVE);

    place(SDL_SCANCODE_ESCAPE, .ESCAPE);
    place(SDL_SCANCODE_RETURN, .ENTER);
    place(SDL_SCANCODE_TAB, .TAB);
    place(SDL_SCANCODE_BACKSPACE, .BACKSPACE);
    place(SDL_SCANCODE_INSERT, .INSERT);
    place(SDL_SCANCODE_DELETE, .DELETE);
    place(SDL_SCANCODE_RIGHT, .RIGHT);
    place(SDL_SCANCODE_LEFT, .LEFT);
    place(SDL_SCANCODE_DOWN, .DOWN);
    place(SDL_SCANCODE_UP, .UP);
    place(SDL_SCANCODE_PAGEUP, .PAGE_UP);
    place(SDL_SCANCODE_PAGEDOWN, .PAGE_DOWN);
    place(SDL_SCANCODE_HOME, .HOME);
    place(SDL_SCANCODE_END, .END);

    place(SDL_SCANCODE_CAPSLOCK, .CAPS_LOCK);
    place(SDL_SCANCODE_SCROLLLOCK, .SCROLL_LOCK);
    place(SDL_SCANCODE_NUMLOCKCLEAR, .NUM_LOCK);
    place(SDL_SCANCODE_PRINTSCREEN, .PRINT_SCREEN);
    place(SDL_SCANCODE_PAUSE, .PAUSE);

    place(SDL_SCANCODE_KP_PERIOD, .KP_DECIMAL);
    place(SDL_SCANCODE_KP_DIVIDE, .KP_DIVIDE);
    place(SDL_SCANCODE_KP_MULTIPLY, .KP_MULTIPLY);
    place(SDL_SCANCODE_KP_MINUS, .KP_SUBTRACT);
    place(SDL_SCANCODE_KP_PLUS, .KP_ADD);
    place(SDL_SCANCODE_KP_ENTER, .KP_ENTER);
    place(SDL_SCANCODE_KP_EQUALS, .KP_EQUAL);

    place(SDL_SCANCODE_LSHIFT, .LEFT_SHIFT);
    place(SDL_SCANCODE_LCTRL, .LEFT_CONTROL);
    place(SDL_SCANCODE_LALT, .LEFT_ALT);
    place(SDL_SCANCODE_LGUI, .LEFT_SUPER);
    place(SDL_SCANCODE_RSHIFT, .RIGHT_SHIFT);
    place(SDL_SCANCODE_RCTRL, .RIGHT_CONTROL);
    place(SDL_SCANCODE_RALT, .RIGHT_ALT);
    place(SDL_SCANCODE_RGUI, .RIGHT_SUPER);
    place(SDL_SCANCODE_APPLICATION, .KB_MENU);

    place(SDL_SCANCODE_AC_BACK, .BACK);
    place(SDL_SCANCODE_MENU, .MENU);
    place(SDL_SCANCODE_VOLUMEUP, .VOLUME_UP);
    place(SDL_SCANCODE_VOLUMEDOWN, .VOLUME_DOWN);
    return keys;
}
