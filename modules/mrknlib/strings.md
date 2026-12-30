# Characters and strings

These calls read and write UTF-8, and cut, join and change texts. They need no
window and draw nothing. [Text and fonts](fonts.md) shows how to draw a text.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    line := "red_apple,12,0.25";
    parts := text_split(line, #char ",");
    name := text_to_pascal(parts[0]);
    count := text_to_integer(parts[1]);
    price := text_to_float(parts[2]);
    print("% times % for % each\n", count, name, price);
}
```

This prints `12 times RedApple for 0.25 each`.

A Jai string has a length and no zero byte at its end. A text can hold any byte,
also a zero byte. Places and lengths count bytes, not characters. In `éx` the `x`
starts at byte 2.

## Characters

A codepoint is the number of a character. In UTF-8 a character has one to four
bytes.

| Call | What it returns |
| --- | --- |
| `load_codepoints(text)` | The numbers of all characters. Free the list with `array_free`. |
| `load_utf8(codepoints)` | A text from such a list. Free it with `free`. |
| `get_codepoint_count(text)` | How many characters the text has. |
| `codepoint, size := get_codepoint(text, position)` | The character that starts at this byte, and how many bytes it has. Without a position it is the first one. |
| `codepoint, size := get_codepoint_next(text, position)` | The same as `get_codepoint`. |
| `codepoint, size := get_codepoint_previous(text, position)` | The character that ends before this byte. |
| `codepoint_to_utf8(codepoint)` | The bytes of one character. |

Add the size to go forward and subtract it to go back.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    text := "Aé🙂";
    position := 0;
    while position < text.count {
        codepoint, size := get_codepoint(text, position);
        print("% has % bytes\n", codepoint, size);
        position += size;
    }

    _, last_size := get_codepoint_previous(text, text.count);
    text.count -= last_size;
    print("%\n", text);
}
```

The sizes are 1, 2 and 4. The last lines take one character away, as the backspace
key does, so `Aé` is left.

- **Nothing left to read** gives 0 and 0. That is the end of the text for the first
  two calls, position 0 for `get_codepoint_previous`, and every position outside of
  the text. A zero byte in the text gives 0 and 1.
- **A broken byte** gives `?` and size 1. The next byte is then read on its own.
  [`draw_text`](fonts.md#characters) does the same. The way back finds the same
  characters as the way forward.
- A position in the middle of a character gives `?` and size 1, in both directions.
- **A number that is no character** gives an empty text in `codepoint_to_utf8`, and
  `load_utf8` leaves it out. These are negative numbers, numbers above `0x10FFFF`,
  and `0xD800` to `0xDFFF`, which UTF-8 does not allow.
- `get_char_pressed` gives a `u32`. Write `codepoint_to_utf8(xx letter)`.

## Cut, join and replace

| Call | What it returns |
| --- | --- |
| `load_text_lines(text)` | The lines of a text. Free the list with `array_free`. |
| `text_split(text, delimiter)` | The pieces between the delimiters, for example `#char ","`. |
| `text_join(text_list, delimiter)` | All texts of a list, with the delimiter between them. |
| `text_subtext(text, position, length)` | A part of the text. |
| `text_remove_spaces(text)` | The text without its spaces. Tabs and line breaks stay. |
| `text_find_index(text, search)` | The place of the first match, or -1. |
| `get_text_between(text, begin, end)` | What stands between two markers. |
| `text_replace(text, search, replacement)` | The text with every match replaced. |
| `text_replace_between(text, begin, end, replacement)` | The text with a new part between the markers. The markers stay. |
| `text_insert(text, insert, position)` | The text with another one put in at this byte. |
| `text_replace_alloc`, `text_replace_between_alloc`, `text_insert_alloc` | The same as the calls without `_alloc`, but the text is yours. |

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    page := "<title>Snake</title>";
    print("%\n", get_text_between(page, "<title>", "</title>"));
    print("%\n", text_replace_between(page, "<title>", "</title>", "Bricks"));
    print("%\n", text_join(text_split("1.2.3", #char "."), " - "));
}
```

This prints `Snake`, `<title>Bricks</title>` and `1 - 2 - 3`.

These cases follow raylib and can surprise you.

- If a marker is missing, `get_text_between` and `text_replace_between` give an
  empty text, not the old one. The second marker counts only behind the first.
- `text_replace` with an empty `search` gives an empty text.
- `text_insert` with a negative position gives an empty text. A position behind the
  end puts the text at the end.
- `text_subtext` with a negative position gives an empty text. A length that is too
  large stops at the end.
- `text_find_index` finds an empty `search` at 0. An empty marker is found at once
  too.
- An empty text has one line and one piece, and both are empty. A line break at the
  end adds an empty line.
- `load_text_lines` splits at `\n`. In a file with Windows line breaks each line
  keeps its `\r`.

## Upper and lower case

These calls change only the letters A to Z. `é` stays as it is.

| Text | `text_to_pascal` | `text_to_camel` | `text_to_snake` |
| --- | --- | --- | --- |
| `player_score` | `PlayerScore` | `playerScore` | `player_score` |
| `PlayerScore` | `PlayerScore` | `playerScore` | `player_score` |
| `red apple` | `Red apple` | `red apple` | `red_apple` |
| `HTTPRequest` | `HTTPRequest` | `hTTPRequest` | `http_request` |

`text_to_upper(text)` and `text_to_lower(text)` change every letter.

`text_to_pascal` and `text_to_camel` take away each `_` except one at the start. The
letter after that one stays as it is, so `_a_b` becomes `_aB`.

## Numbers

| Call | What it returns |
| --- | --- |
| `text_to_integer(text)` | The whole number at the start of the text. |
| `text_to_float(text)` | The number at the start of the text, with a dot for the fraction. |

Both take a sign and stop at the first other character, so `12px` gives 12. Without a
number at the start the result is 0. `.5` is a number for `text_to_float`. A space in
front gives 0 too. A whole number that is too large gives the nearest end of `s32`.

`text_to_float` calculates as raylib does. The last digit can be off, and `1e5` gives 1.
`Basic` has `value, ok, rest := string_to_float(text)`. It gives the nearest `float32`,
reads `1e5`, skips spaces in front and tells you whether there was a number.

## Who frees what

- `load_codepoints` and `load_text_lines` give you a list. Free it with `array_free`.
- `load_utf8` and the three `_alloc` calls give you a text. Free it with `free`, also
  if it is empty.
- The list of `text_split` and the texts of all other calls are in temporary storage. They
  stay until `reset_temporary_storage()`. Use `copy_string` to keep a text.
- The lines of `load_text_lines` and the pieces of `text_split` are parts of the text
  that you gave. Do not free them. They change when that text changes and are gone when
  it is freed. Use `copy_string` to keep one.

## What Jai already has

| raylib | Jai |
| --- | --- |
| `TextIsEqual` | `a == b` |
| `TextLength` | `text.count` |
| `TextFormat` | `tprint(format, ..args)` |
| `TextCopy` | `copy_string(text)` |
| `TextAppend` | `append(*builder, text)` with a `String_Builder` |
| `UnloadUTF8` | `free(text)` |
| `UnloadCodepoints`, `UnloadTextLines` | `array_free(list)` |

`copy_string` makes room for the copy. raylib's `TextCopy` needs a buffer that is large
enough. A `String_Builder` grows with every `append`.

```jai
#import "Basic";

main :: () {
    title := copy_string("Snake");
    defer free(title);

    builder: String_Builder;
    append(*builder, title);
    append(*builder, " - level ");
    append(*builder, "3");
    text := builder_to_string(*builder);
    defer free(text);
    print("%\n", text);
}
```

This prints `Snake - level 3`. For a buffer of a fixed size, keep the position yourself.

```jai
#import "Basic";

append_at :: (buffer: [] u8, position: *s64, text: string) -> bool {
    if position.* < 0 || position.* > buffer.count return false;
    if text.count > buffer.count - position.* return false;
    memcpy(buffer.data + position.*, text.data, text.count);
    position.* += text.count;
    return true;
}

main :: () {
    buffer: [16] u8;
    position: s64;
    append_at(buffer, *position, "Score ");
    append_at(buffer, *position, "120");
    text := string.{position, buffer.data};
    print("%\n", text);
}
```

This prints `Score 120`. The position moves on by the length of each text, as in raylib.
`append_at` returns `false` when the text does not fit or the position lies outside the
buffer. raylib writes there anyway.
raylib also puts a zero byte behind the text. A Jai string needs none.

## Differences from raylib

- There is no limit of 1,024 bytes or 128 pieces. A longer text gives a cut, an empty
  or an incomplete result in raylib.
- raylib stops at the first zero byte. Here a zero byte is a byte like any other, and
  `text_split` can split at it.
- Most raylib functions return a text in a buffer that their next call overwrites. Here every text in temporary storage stays until
  `reset_temporary_storage()`.
- raylib copies the lines of `LoadTextLines` and the pieces of `TextSplit`. Here they are
  parts of your text. A program from raylib that frees or changes the text first has to
  copy them.
- raylib moves a pointer. Here you pass a position. At the end of a text raylib gives 0
  and 1, here it is 0 and 0.
- raylib has two readers that differ for damaged texts. `GetCodepoint` is strict and
  skips up to 4 bytes after an error. `GetCodepointNext` accepts forms that UTF-8 does
  not allow. Both calls are strict here and skip one byte, so the count and the list of a
  damaged text can differ from raylib. Texts without damage give the same results.
- `GetCodepointPrevious` can read bytes in front of the text, and it can return a size
  that does not lead back to its start. Here it never leaves the text.
- raylib writes bytes that are not valid UTF-8 for negative numbers and for `0xD800` to
  `0xDFFF`. Here these numbers give no bytes.
- raylib's `TextToInteger` has no fixed result for a number that does not fit into `s32`.
- raylib returns `NULL` from `TextReplaceAlloc` when the search text is empty and from
  `TextReplaceBetweenAlloc` when a marker is not in the text. Here you get an empty text.
  If the search text does not occur, both give you a copy of the text.

See the [checks](../../verification/scenarios/strings.md) for the expected results.
