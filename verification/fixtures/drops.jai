#load "dummy_input.jai";

queue_drop :: (type: u32, path: string, id: SDL.SDL_WindowID = fixture_id) {
    check(source_count < sources.count && path.count < sources[0].count, "drop source fits");
    source := *sources[source_count];
    source_count += 1;
    memset(source.data, 0, source.count);
    memcpy(source.data, path.data, path.count);

    event: SDL.SDL_Event;
    event.type = xx type;
    event.drop.windowID = id;
    if path event.drop.data = source.data;
    queue_event(event);
}

poll_drops :: () {
    poll_snapshot();
    for *sources memset(it.data, #char "?", it.count - 1);
    source_count = 0;
}

expect_drops :: (label: string, expected: .. string) {
    paths := m.load_dropped_files();
    check(m.is_file_dropped() == (expected.count > 0), "%: a file is dropped: %", label, m.is_file_dropped());
    check(paths.count == expected.count, "%: % paths, expected %", label, paths.count, expected.count);
    for expected check(paths[it_index] == it, "%: path % is '%', expected '%'", label, it_index, paths[it_index], it);
}

FIRST :: "C:\\drop\\plain.png";
SECOND :: "C:\\drop\\\xC3\x9Cbung \xE6\x97\xA5\xE6\x9C\xAC.txt";
THIRD :: "D:\\a folder";

queue_two_paths :: () {
    queue_drop(SDL.SDL_EVENT_DROP_BEGIN, "");
    queue_drop(SDL.SDL_EVENT_DROP_FILE, FIRST);
    queue_drop(SDL.SDL_EVENT_DROP_FILE, SECOND);
    queue_drop(SDL.SDL_EVENT_DROP_COMPLETE, "");
}

session :: () {
    before := live_allocations();
    expect_drops("closed window");
    open_fixture_window();
    expect_drops("no drop yet");

    queue_two_paths();
    poll_drops();
    expect_drops("two paths", FIRST, SECOND);
    expect_drops("same snapshot", FIRST, SECOND);
    poll_drops();
    expect_drops("poll without events", FIRST, SECOND);

    queue_drop(SDL.SDL_EVENT_DROP_BEGIN, "");
    queue_drop(SDL.SDL_EVENT_DROP_FILE, THIRD);
    queue_drop(SDL.SDL_EVENT_DROP_COMPLETE, "");
    poll_drops();
    expect_drops("next drop", THIRD);
    m.unload_dropped_files(m.load_dropped_files());
    expect_drops("unloaded");
    poll_drops();
    expect_drops("poll after unloading");

    queue_two_paths();
    queue_drop(SDL.SDL_EVENT_DROP_BEGIN, "");
    queue_drop(SDL.SDL_EVENT_DROP_FILE, THIRD);
    queue_drop(SDL.SDL_EVENT_DROP_COMPLETE, "");
    poll_drops();
    expect_drops("two drops in one poll", THIRD);

    queue_drop(SDL.SDL_EVENT_DROP_BEGIN, "", id = fixture_id + 1);
    queue_drop(SDL.SDL_EVENT_DROP_FILE, FIRST, id = fixture_id + 1);
    queue_drop(SDL.SDL_EVENT_DROP_COMPLETE, "", id = fixture_id + 1);
    queue_drop(SDL.SDL_EVENT_DROP_BEGIN, "");
    queue_drop(SDL.SDL_EVENT_DROP_TEXT, "dragged words");
    queue_drop(SDL.SDL_EVENT_DROP_COMPLETE, "");
    poll_drops();
    expect_drops("another window and text", THIRD);

    queue_drop(SDL.SDL_EVENT_DROP_BEGIN, "", id = 0);
    queue_drop(SDL.SDL_EVENT_DROP_FILE, FIRST, id = 0);
    queue_drop(SDL.SDL_EVENT_DROP_COMPLETE, "", id = 0);
    poll_drops();
    expect_drops("no window", FIRST);

    m.close_window();
    expect_drops("closed after a drop");
    open_fixture_window();
    expect_drops("reopened");

    reset_temporary_storage();
    queue_two_paths();
    {
        push_allocator(temp);
        poll_drops();
    }
    overwrite_temporary_storage();
    expect_drops("paths outlive temporary storage", FIRST, SECOND);
    m.close_window();
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
}

main :: () {
    run_in_both_modes(session);
    print("PASS drops\n");
}

#scope_file

sources: [8] [64] u8;
source_count: s64;
