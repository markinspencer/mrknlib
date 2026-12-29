#import "Basic";
#import "Math";
mrknlib :: #import "mrknlib";

Encoded :: struct {
    codepoint: s32;
    bytes: string;
}

Replacement :: struct {
    text, search, replacement, expected: string;
}

Between :: struct {
    text, begin, end, found, replaced: string;
}

Words :: struct {
    text, pascal, camel, snake: string;
}

live_allocations: s64;

check :: (condition: bool, name: string) {
    if condition return;
    print("FAIL %\n", name);
    exit(1);
}

check_text :: (actual: string, expected: string, name: string) {
    check(actual == expected, tprint("% gave [%] instead of [%]", name, actual, expected));
}

check_list :: (actual: [] string, expected: [] string, name: string) {
    check(actual.count == expected.count, tprint("% gave % parts instead of %", name, actual.count, expected.count));
    for actual check_text(it, expected[it_index], tprint("% part %", name, it_index));
}

check_character :: (codepoint: s32, size: s32, expected: s32, expected_size: s32, name: string) {
    check(codepoint == expected && size == expected_size,
          tprint("% gave % and % instead of % and %", name, codepoint, size, expected, expected_size));
}

repeated :: (text: string, count: s64) -> string {
    builder: String_Builder;
    for 1..count append(*builder, text);
    return builder_to_string(*builder,, temp);
}

check_walk :: (text: string, codepoints: [] s32, sizes: [] s32) {
    check(mrknlib.get_codepoint_count(text) == codepoints.count, tprint("count of [%]", text));

    list := mrknlib.load_codepoints(text);
    defer array_free(list);
    check(list.count == codepoints.count, tprint("length of the list of [%]", text));

    position: s64;
    for codepoints {
        check(list[it_index] == it, tprint("codepoint % of [%] in the list", it_index, text));
        codepoint, size := mrknlib.get_codepoint(text, position);
        check_character(codepoint, size, it, sizes[it_index], tprint("byte % of [%]", position, text));
        codepoint, size = mrknlib.get_codepoint_next(text, position);
        check_character(codepoint, size, it, sizes[it_index], tprint("next from byte % of [%]", position, text));
        position += size;
    }
    check(position == text.count, tprint("the walk through [%] ends at its end", text));

    for < codepoints {
        codepoint, size := mrknlib.get_codepoint_previous(text, position);
        check_character(codepoint, size, it, sizes[it_index], tprint("previous from byte % of [%]", position, text));
        position -= size;
    }
    check(position == 0, tprint("the walk back through [%] ends at its start", text));
}

check_characters :: () {
    check_walk("Aé🙂", .[0x41, 0xe9, 0x1f642], .[1, 2, 4]);
    check_walk("a\x00é", .[0x61, 0, 0xe9], .[1, 1, 2]);
    check_walk("", .[], .[]);

    limits := Encoded.[
        .{0, "\x00"}, .{0x7f, "\x7f"}, .{0x80, "\xc2\x80"}, .{0x7ff, "\xdf\xbf"},
        .{0x800, "\xe0\xa0\x80"}, .{0xd7ff, "\xed\x9f\xbf"}, .{0xe000, "\xee\x80\x80"}, .{0xffff, "\xef\xbf\xbf"},
        .{0x10000, "\xf0\x90\x80\x80"}, .{0x10ffff, "\xf4\x8f\xbf\xbf"},
    ];
    for limits {
        check_text(mrknlib.codepoint_to_utf8(it.codepoint), it.bytes, tprint("bytes of codepoint %", it.codepoint));
        check_walk(it.bytes, .[it.codepoint], .[cast(s32) it.bytes.count]);
    }
    for s32.[-1, S32_MIN, 0xd800, 0xdfff, 0x110000, S32_MAX] {
        check_text(mrknlib.codepoint_to_utf8(it), "", tprint("the number % is no character", it));
    }

    text := mrknlib.load_utf8(.[0x41, 0xd800, 0xe9, -1, 0x1f642, 0x110000]);
    defer free(text);
    check_text(text, "Aé🙂", "a list with numbers that are no characters");
}

check_damaged_texts :: () {
    damaged := string.[
        "\x80", "\xbf", "\xc3", "\xc0\x80", "\xc1\xbf", "\xe0\x80\x80", "\xe0\x9f\xbf", "\xf0\x80\x80\x80", "\xf0\x8f\xbf\xbf",
        "\xed\xa0\x80", "\xed\xbf\xbf", "\xf4\x90\x80\x80", "\xf5\x80\x80\x80", "\xff\xfe", "\xe2\x82", "\xf0\x9f\x99",
        "\x80\x80\x80\x80\x80\x80",
    ];
    for damaged {
        marks := NewArray(it.count, s32, allocator = temp);
        ones := NewArray(it.count, s32, allocator = temp);
        for * marks it.* = #char "?";
        for * ones it.* = 1;
        check_walk(it, marks, ones);
    }
    check_walk("a\xc3é\xe2\x82z", .[0x61, 0x3f, 0xe9, 0x3f, 0x3f, 0x7a], .[1, 1, 2, 1, 1, 1]);
    check_walk("é\x80", .[0xe9, 0x3f], .[2, 1]);

    codepoint, size := mrknlib.get_codepoint("🙂", 2);
    check_character(codepoint, size, #char "?", 1, "a position inside a character");
    codepoint, size = mrknlib.get_codepoint_previous("🙂", 2);
    check_character(codepoint, size, #char "?", 1, "back from a position inside a character");
}

check_positions_outside :: () {
    for position: s64.[S64_MIN, -1, 3, 4, S64_MAX] {
        codepoint, size := mrknlib.get_codepoint("abc", position);
        check_character(codepoint, size, 0, 0, tprint("position % of 3 bytes", position));
        codepoint, size = mrknlib.get_codepoint_next("abc", position);
        check_character(codepoint, size, 0, 0, tprint("next at position % of 3 bytes", position));
    }
    for position: s64.[S64_MIN, -1, 0, 4, S64_MAX] {
        codepoint, size := mrknlib.get_codepoint_previous("abc", position);
        check_character(codepoint, size, 0, 0, tprint("previous at position % of 3 bytes", position));
    }

    check_text(mrknlib.text_subtext("éx", 2, 1), "x", "the third byte");
    check_text(mrknlib.text_subtext("score", 1, 3), "cor", "a part in the middle");
    check_text(mrknlib.text_subtext("score", 3, S64_MAX), "re", "a part longer than the rest");
    for position: s64.[S64_MIN, -1, 5, S64_MAX] check_text(mrknlib.text_subtext("score", position, 2), "", tprint("a part at %", position));
    for length: s64.[S64_MIN, -1, 0] check_text(mrknlib.text_subtext("score", 1, length), "", tprint("a part of length %", length));

    check_text(mrknlib.text_insert("score", "[]", 0), "[]score", "insert at the start");
    check_text(mrknlib.text_insert("score", "[]", 2), "sc[]ore", "insert in the middle");
    for position: s64.[5, 6, S64_MAX] check_text(mrknlib.text_insert("score", "[]", position), "score[]", tprint("insert at %", position));
    for position: s64.[S64_MIN, -1] check_text(mrknlib.text_insert("score", "[]", position), "", tprint("insert at %", position));
}

check_searching :: () {
    check(mrknlib.text_find_index("éx", "x") == 2, "a place counts bytes");
    check(mrknlib.text_find_index("éx", "z") == -1, "a text that is not there");
    check(mrknlib.text_find_index("a\x00b\x00b", "b") == 2, "a place after a zero byte");
    check(mrknlib.text_find_index("abc", "") == 0, "an empty search is found at the start");
    check(mrknlib.text_find_index("ab", "abc") == -1, "a search longer than the text");

    replacements := Replacement.[
        .{"one two one", "one", "three", "three two three"},
        .{"aaaa", "aa", "b", "bb"},
        .{"a-b-c", "-", "", "abc"},
        .{"abc", "z", "y", "abc"},
        .{"a\x00b", "\x00", "é", "aéb"},
        .{"abc", "", "x", ""},
        .{"", "a", "b", ""},
    ];
    for replacements {
        check_text(mrknlib.text_replace(it.text, it.search, it.replacement), it.expected, tprint("replace % in %", it.search, it.text));
        owned := mrknlib.text_replace_alloc(it.text, it.search, it.replacement);
        check_text(owned, it.expected, tprint("replace % in % for a text of your own", it.search, it.text));
        free(owned);
    }

    betweens := Between.[
        .{"<b>old</b>", "<b>", "</b>", "old", "<b>new</b>"},
        .{"a|b|c|d", "|", "|", "b", "a|new|c|d"},
        .{"()", "(", ")", "", "(new)"},
        .{"a)b(c)", "(", ")", "c", "a)b(new)"},
        .{"(a", "(", ")", "", ""},
        .{"a)", "(", ")", "", ""},
        .{"ab|cd", "", "|", "ab", "new|cd"},
        .{"ab|cd", "|", "", "", "ab|newcd"},
    ];
    for betweens {
        check_text(mrknlib.get_text_between(it.text, it.begin, it.end), it.found, tprint("between % and % in %", it.begin, it.end, it.text));
        check_text(mrknlib.text_replace_between(it.text, it.begin, it.end, "new"), it.replaced, tprint("replace between % and % in %", it.begin, it.end, it.text));
        owned := mrknlib.text_replace_between_alloc(it.text, it.begin, it.end, "new");
        check_text(owned, it.replaced, tprint("replace between % and % in % for a text of your own", it.begin, it.end, it.text));
        free(owned);
    }
    check_text(mrknlib.text_remove_spaces(" a  b\tc\n "), "ab\tc\n", "only spaces go away");
}

check_lists :: () {
    text := "one\r\n\nthree\n";
    lines := mrknlib.load_text_lines(text);
    check_list(lines, .["one\r", "", "three", ""], "lines");
    check(lines[2].data == text.data + 6, "a line is a part of the text");
    array_free(lines);
    lines = mrknlib.load_text_lines("");
    check_list(lines, .[""], "lines of an empty text");
    array_free(lines);

    pieces := mrknlib.text_split(",a,,b", #char ",");
    check_list(pieces, .["", "a", "", "b"], "pieces");
    check_list(mrknlib.text_split("", #char ","), .[""], "pieces of an empty text");
    check_list(mrknlib.text_split("a\x00b", 0), .["a", "b"], "pieces at a zero byte");

    check_text(mrknlib.text_join(pieces, ","), ",a,,b", "joining the pieces again");
    check_text(mrknlib.text_join(.["a", "b", "c"], ", "), "a, b, c", "no delimiter at the end");
    check_text(mrknlib.text_join(.["a", "b"], ""), "ab", "join without a delimiter");
    check_text(mrknlib.text_join(.[], ","), "", "join nothing");
}

check_words :: () {
    check_text(mrknlib.text_to_upper("Level 2 é_z{"), "LEVEL 2 é_Z{", "upper case");
    check_text(mrknlib.text_to_lower("LEVEL 2 É_Z["), "level 2 É_z[", "lower case");

    words := Words.[
        .{"player_score", "PlayerScore", "playerScore", "player_score"},
        .{"Player_score", "PlayerScore", "playerScore", "player_score"},
        .{"PlayerScore", "PlayerScore", "playerScore", "player_score"},
        .{"red_apple", "RedApple", "redApple", "red_apple"},
        .{"red apple", "Red apple", "red apple", "red_apple"},
        .{"HTTPRequest", "HTTPRequest", "hTTPRequest", "http_request"},
        .{"a__b_", "AB", "aB", "a__b_"},
        .{"_a_b", "_aB", "_aB", "_a_b"},
        .{"  a  B ", "  a  B ", "  a  B ", "a_b_"},
        .{"level2Map", "Level2Map", "level2Map", "level2map"},
        .{"", "", "", ""},
    ];
    for words {
        check_text(mrknlib.text_to_pascal(it.text), it.pascal, tprint("Pascal case of [%]", it.text));
        check_text(mrknlib.text_to_camel(it.text), it.camel, tprint("camel case of [%]", it.text));
        check_text(mrknlib.text_to_snake(it.text), it.snake, tprint("snake case of [%]", it.text));
    }
}

check_numbers :: () {
    whole := Encoded.[
        .{-12, "-12"}, .{12, "+12"}, .{12, "0012px"}, .{12, "12.9"}, .{0, ""}, .{0, "-"}, .{0, "px"}, .{0, " 12"}, .{0, "--1"},
        .{S32_MAX, "2147483647"}, .{S32_MIN, "-2147483648"}, .{S32_MAX, "2147483648"}, .{S32_MIN, "-2147483649"},
        .{S32_MAX, "99999999999999999999999999"}, .{S32_MIN, "-99999999999999999999999999"},
    ];
    for whole check(mrknlib.text_to_integer(it.bytes) == it.codepoint, tprint("whole number in [%]", it.bytes));

    texts := string.["0.25", "-0.25", "+3", ".5", "5.", "1.5.5", "1e5", "", "-", " 1", "12.75m"];
    values := float32.[0.25, -0.25, 3, 0.5, 5, 1.5, 1, 0, 0, 0, 12.75];
    for texts check(mrknlib.text_to_float(it) == values[it_index], tprint("number in [%]", it));
}

check_long_texts :: () {
    long := repeated("aB_", 2000);
    check(mrknlib.get_codepoint_count(long) == 6000, "count of a long text");
    check_text(mrknlib.text_subtext(long, 3, 5997), repeated("aB_", 1999), "a long part");
    check_text(mrknlib.text_remove_spaces(repeated("a ", 3000)), repeated("a", 3000), "spaces in a long text");
    check_text(mrknlib.text_replace(long, "B_", "123456"), repeated("a123456", 2000), "a long replacement");
    check_text(mrknlib.get_text_between(tprint("<%>", long), "<", ">"), long, "a long text between two markers");
    check_text(mrknlib.text_replace_between("<>", "<", ">", long), tprint("<%>", long), "a long text put between two markers");
    check_text(mrknlib.text_insert(long, long, 3000), repeated("aB_", 4000), "a long text put into another");
    check_text(mrknlib.text_to_upper(long), repeated("AB_", 2000), "a long text in upper case");
    check_text(mrknlib.text_to_lower(long), repeated("ab_", 2000), "a long text in lower case");
    check_text(mrknlib.text_to_pascal(long), repeated("AB", 2000), "a long text in Pascal case");
    check_text(mrknlib.text_to_snake(repeated("aB", 2000)), tprint("%1a_b", repeated("a_b", 1999)), "a long text in snake case");
    pieces := mrknlib.text_split(long, #char "_");
    check(pieces.count == 2001 && pieces[1999] == "aB" && !pieces[2000], "2001 pieces");
    check_text(mrknlib.text_join(pieces, "_"), long, "2001 pieces joined again");
}

count_allocations :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, allocator_data: *void) -> *void {
    heap := context.default_allocator;
    result := heap.proc(mode, size, old_size, old_memory, heap.data);
    if mode == .ALLOCATE && result live_allocations += 1;
    if mode == .RESIZE && !old_memory && result live_allocations += 1;
    if mode == .FREE && old_memory live_allocations -= 1;
    return result;
}

check_blocks :: (expected: s64, name: string) {
    check(live_allocations == expected, tprint("% leaves % blocks instead of %", name, live_allocations, expected));
}

check_ownership :: () {
    long := repeated("a_b ", 3000);
    push_allocator(.{count_allocations, null});

    codepoints := mrknlib.load_codepoints(long);
    check_blocks(1, "load_codepoints");
    text := mrknlib.load_utf8(codepoints);
    check_blocks(2, "load_utf8");
    lines := mrknlib.load_text_lines(long);
    check_blocks(3, "load_text_lines");
    replaced := mrknlib.text_replace_alloc(long, "a", "123");
    check_blocks(4, "text_replace_alloc");
    between := mrknlib.text_replace_between_alloc(long, "a", "b", long);
    check_blocks(5, "text_replace_between_alloc");
    inserted := mrknlib.text_insert_alloc(long, long, 5);
    check_blocks(6, "text_insert_alloc");
    array_free(codepoints);
    array_free(lines);
    for string.[text, replaced, between, inserted] free(it);
    check_blocks(0, "freeing each result once");

    array_free(mrknlib.load_codepoints(""));
    array_free(mrknlib.load_text_lines(""));
    free(mrknlib.load_utf8(.[]));
    free(mrknlib.text_replace_alloc("abc", "", "x"));
    free(mrknlib.text_replace_alloc("abc", "abc", ""));
    free(mrknlib.text_replace_between_alloc("abc", "(", ")", "x"));
    free(mrknlib.text_insert_alloc("abc", "x", -1));
    check_blocks(0, "freeing empty results");

    mrknlib.codepoint_to_utf8(0x1f642);
    mrknlib.text_subtext(long, 1, 9000);
    mrknlib.text_remove_spaces(long);
    mrknlib.get_text_between(long, "a", "b");
    mrknlib.text_replace(long, "a", "123");
    mrknlib.text_replace_between(long, "a", "b", long);
    mrknlib.text_insert(long, long, 5);
    mrknlib.text_join(mrknlib.text_split(long, #char "_"), "--");
    mrknlib.text_to_upper(long);
    mrknlib.text_to_lower(long);
    mrknlib.text_to_pascal(long);
    mrknlib.text_to_snake(long);
    mrknlib.text_to_camel(long);
    mrknlib.text_to_integer(long);
    mrknlib.text_to_float(long);
    mrknlib.text_find_index(long, "z");
    check_blocks(0, "a call with a result in temporary storage");
}

main :: () {
    check_characters();
    check_damaged_texts();
    check_positions_outside();
    check_searching();
    check_lists();
    check_words();
    check_numbers();
    check_long_texts();
    check_ownership();
    print("PASS characters and strings\n");
}
