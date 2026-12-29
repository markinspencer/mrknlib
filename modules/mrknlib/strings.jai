load_text_lines :: (text: string) -> [] string {
    return String.split(text, cast(u8) #char "\n");
}

text_subtext :: (text: string, position: int, length: int) -> string {
    if position < 0 || length <= 0 return "";
    return copy_temporary_string(String.slice(text, position, length));
}

text_remove_spaces :: (text: string) -> string {
    return text_replace(text, " ", "");
}

get_text_between :: (text: string, begin: string, end: string) -> string {
    first, last, found := find_between(text, begin, end);
    if !found return "";
    return copy_temporary_string(String.slice(text, first, last - first));
}

text_replace :: (text: string, search: string, replacement: string) -> string {
    return text_replace_alloc(text, search, replacement,, temp);
}

text_replace_alloc :: (text: string, search: string, replacement: string) -> string {
    if !search return .{};
    result := String.replace(text, search, replacement);
    return result;
}

text_replace_between :: (text: string, begin: string, end: string, replacement: string) -> string {
    return text_replace_between_alloc(text, begin, end, replacement,, temp);
}

text_replace_between_alloc :: (text: string, begin: string, end: string, replacement: string) -> string {
    first, last, found := find_between(text, begin, end);
    if !found return .{};
    return String.join(String.slice(text, 0, first), replacement, String.slice(text, last, text.count));
}

text_insert :: (text: string, insert: string, position: int) -> string {
    return text_insert_alloc(text, insert, position,, temp);
}

text_insert_alloc :: (text: string, insert: string, position: int) -> string {
    if position < 0 return .{};
    return String.join(String.slice(text, 0, position), insert, String.slice(text, position, text.count));
}

text_join :: (text_list: [] string, delimiter: string) -> string {
    return String.join(..text_list, separator = delimiter,, temp);
}

text_split :: (text: string, delimiter: u8) -> [] string {
    return String.split(text, delimiter,, temp);
}

text_find_index :: (text: string, search: string) -> s32 {
    return to_s32(find(text, search));
}

text_to_upper :: (text: string) -> string {
    return String.to_upper_copy(text,, temp);
}

text_to_lower :: (text: string) -> string {
    return String.to_lower_copy(text,, temp);
}

text_to_pascal :: (text: string) -> string {
    result := join_words(text);
    if result result.data[0] = to_upper(result[0]);
    return result;
}

text_to_snake :: (text: string) -> string {
    result := talloc_string(2 * text.count);
    result.count = 0;
    for byte, i: text {
        if byte == #char " " {
            add_separator(*result);
            continue;
        }
        if starts_word(text, i) add_separator(*result);
        add_byte(*result, to_lower(byte));
    }
    return result;
}

text_to_camel :: (text: string) -> string {
    result := join_words(text);
    if result result.data[0] = to_lower(result[0]);
    return result;
}

text_to_integer :: (text: string) -> s32 {
    negative, digits := split_sign(text);
    value: s64;
    for digits {
        if !is_digit(it) break;
        value = min(value * 10 + it - #char "0", BEYOND_S32);
    }
    return to_s32(ifx negative then -value else value);
}

text_to_float :: (text: string) -> float32 {
    negative, digits := split_sign(text);
    value: float32;
    divisor: float32 = 1;
    after_point := false;
    for digits {
        if it == #char "." && !after_point {
            after_point = true;
            continue;
        }
        if !is_digit(it) break;
        digit := cast(float32) (it - #char "0");
        if after_point {
            divisor *= 10;
            value += digit / divisor;
        } else {
            value = value * 10 + digit;
        }
    }
    return ifx negative then -value else value;
}

#scope_file

#import "Basic";

String :: #import "String";

BEYOND_S32 :: 1 << 32;

find :: (text: string, search: string) -> s64 {
    return ifx search then String.find_index_from_left(text, search) else 0;
}

find_between :: (text: string, begin: string, end: string) -> first: s64, last: s64, found: bool {
    begin_index := find(text, begin);
    if begin_index < 0 return 0, 0, false;
    first := begin_index + begin.count;
    length := find(String.slice(text, first, text.count), end);
    if length < 0 return 0, 0, false;
    return first, first + length, true;
}

join_words :: (text: string) -> string {
    result := talloc_string(text.count);
    result.count = 0;
    for byte, i: text {
        if i == 0 {
            add_byte(*result, byte);
        } else if byte != #char "_" {
            add_byte(*result, ifx i > 1 && text[i - 1] == #char "_" then to_upper(byte) else byte);
        }
    }
    return result;
}

starts_word :: (text: string, index: s64) -> bool {
    if index == 0 || !is_capital(text[index]) return false;
    previous := text[index - 1];
    if is_small(previous) return true;
    return is_capital(previous) && index + 1 < text.count && is_small(text[index + 1]);
}

add_separator :: (result: *string) {
    if result.count > 0 && result.data[result.count - 1] != #char "_" add_byte(result, #char "_");
}

add_byte :: (result: *string, byte: u8) {
    result.data[result.count] = byte;
    result.count += 1;
}

is_capital :: (byte: u8) -> bool {
    return byte >= #char "A" && byte <= #char "Z";
}

is_small :: (byte: u8) -> bool {
    return byte >= #char "a" && byte <= #char "z";
}

split_sign :: (text: string) -> negative: bool, digits: string {
    if text && (text[0] == #char "-" || text[0] == #char "+") return text[0] == #char "-", String.slice(text, 1, text.count - 1);
    return false, text;
}
