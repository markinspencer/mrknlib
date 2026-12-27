#load "dummy_input.jai";

SCHEME_ERROR :: "A URL must start with http://, https:// or mailto:.";
CHARACTER_ERROR :: "A URL cannot contain spaces, control characters or double quotes.";

expect_clipboard :: (label: string, expected: string) {
    text, error := m.get_clipboard_text();
    defer free(text);
    check(!error && text == expected, "%: '%' (%), expected '%'", label, text, error, expected);
}

expect_closed :: () {
    ok, error := m.set_clipboard_text("closed");
    check(!ok && error, "write without a window");
    text: string;
    text, error = m.get_clipboard_text();
    check(!text && error, "read without a window");
}

expect_refused :: (url: string, reason: string) {
    ok, error := m.open_url(url);
    check(!ok && error == reason, "URL '%': % '%'", url, ok, error);
}

check_clipboard :: () {
    expect_clipboard("empty clipboard", "");
    for text: string.["caf\xC3\xA9", "\xE6\x97\xA5\xE6\x9C\xAC \xF0\x9F\x98\x80 \"quoted\"", " "] {
        ok, error := m.set_clipboard_text(text);
        check(ok, "write '%': %", text, error);
        expect_clipboard("round trip", text);
    }

    ok, error := m.set_clipboard_text("left\0right");
    check(!ok && error, "null byte");
    expect_clipboard("rejected text changes nothing", " ");

    kept: string;
    ok, error = m.set_clipboard_text("kept");
    kept, error = m.get_clipboard_text();
    ok, error = m.set_clipboard_text("replacement");
    overwrite_temporary_storage();
    check(kept == "kept", "returned text is a copy");
    free(kept);

    ok, error = m.set_clipboard_text("");
    check(ok, "write empty text: %", error);
    expect_clipboard("empty text", "");
}

check_url_refusals :: () {
    for url: string.["", "http", "http:/", "https:mrknlib.invalid", " https://mrknlib.invalid", "www.mrknlib.invalid",
        "ftp://mrknlib.invalid", "file:///Z:/mrknlib-missing/tool.exe", "Z:\\mrknlib-missing\\tool.exe",
        "mrknlib-missing:run", "javascript:void(0)"] {
        expect_refused(url, SCHEME_ERROR);
    }
    for url: string.["http://mrknlib.invalid/\"", "HTTPS://mrknlib.invalid/a b", "MailTo:nobody@mrknlib.invalid\0x",
        "https://mrknlib.invalid/\n", "https://mrknlib.invalid/\x7f"] {
        expect_refused(url, CHARACTER_ERROR);
    }
}

session :: () {
    before := live_allocations();
    expect_closed();
    open_fixture_window();
    check_clipboard();
    check_url_refusals();
    m.close_window();
    expect_closed();
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
}

main :: () {
    run_in_both_modes(session);
    print("PASS clipboard and URL refusals\n");
}
