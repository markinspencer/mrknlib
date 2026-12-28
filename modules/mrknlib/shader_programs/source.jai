DEFAULT_VERTEX_STAGE :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec4 vertexColor;
out vec2 fragTexCoord;
out vec4 fragColor;
uniform mat4 mvp;
void main()
{
    fragTexCoord = vertexTexCoord;
    fragColor = vertexColor;
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL

DEFAULT_FRAGMENT_STAGE :: #string GLSL
#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
out vec4 finalColor;
uniform sampler2D texture0;
uniform vec4 colDiffuse;
void main()
{
    vec4 texelColor = texture(texture0, fragTexCoord);
    finalColor = texelColor*colDiffuse*fragColor;
}
GLSL

OUTPUT_AREA :: "mrkn_outputArea";

compile_stage :: (stage_text: Stage_Text, stage: compiler.Stage, rules := compiler.Rules.VULKAN,
                  keeps_lines := false) -> compiler.Compilation, error: string {
    using stage_text;
    source := complete_source(text, stage);
    defer free(source);
    macros: [] compiler.Macro = .[RESERVED_WORD, OLD_FUNCTION, OLD_CUBE_FUNCTION, AUTHOR_MAIN];
    if stage == .FRAGMENT macros = .[RESERVED_WORD, OLD_FUNCTION, OLD_CUBE_FUNCTION, UPWARD_COORDINATES, UPWARD_CHANGE];
    compiled, messages, error := compiler.compile(source, stage, name, macros, rules, keeps_lines);
    if !error && messages error = tprint("The % stage does not compile. %", STAGE_NAMES[stage], readable(messages, text, name));
    return compiled, error;
}

STAGE_NAMES :: string.["vertex", "fragment"];

version_of :: (text: string) -> s64 {
    from_word := text_from_version(without_mark(text));
    if !from_word return 0;
    number := string_to_int(String.trim_left(after(from_word, "version")));
    return number;
}

name_in_source :: (name: string) -> string {
    return ifx name == RESERVED_WORD.value then RESERVED_WORD.name else name;
}

#scope_file

RESERVED_WORD      :: compiler.Macro.{"sampler", "mrkn_sampler"};
OLD_FUNCTION       :: compiler.Macro.{"texture2D", "texture"};
OLD_CUBE_FUNCTION  :: compiler.Macro.{"textureCube", "texture"};
AUTHOR_MAIN        :: compiler.Macro.{"main", "mrkn_main"};
UPWARD_COORDINATES :: compiler.Macro.{"gl_FragCoord", "mrkn_upward(gl_FragCoord)"};
UPWARD_CHANGE      :: compiler.Macro.{"dFdy(p)", "(-dFdy(p))"};

UPWARD_FUNCTION :: #run tprint("uniform vec4 %1;\nvec4 mrkn_upward(vec4 p) { return vec4(p.x*%1.x, %1.z - p.y*%1.y, p.zw); }\n", OUTPUT_AREA);

VERTEX_END :: #string GLSL

#undef main
void main()
{
    mrkn_main();
    gl_Position.y = -gl_Position.y;
    gl_Position.z = (gl_Position.z + gl_Position.w)*0.5;
}
GLSL

OWN_NAMES :: compiler.Macro.[RESERVED_WORD, AUTHOR_MAIN, .{"gl_FragCoord", "mrkn_upward"}];

BYTE_ORDER_MARK :: "\xEF\xBB\xBF";

complete_source :: (file_text: string, stage: compiler.Stage) -> string {
    text := without_mark(file_text);
    if stage == .VERTEX return sprint("%%", text, VERTEX_END);
    if !String.contains(text, "gl_FragCoord") return copy_string(text);
    before := text_until_after_version(text);
    lines := 1;
    for 0..before.count - 1 if before[it] == #char "\n" lines += 1;
    return sprint("%\n%#line %\n%", before, UPWARD_FUNCTION, lines, slice(text, before.count, text.count - before.count));
}

without_mark :: (text: string) -> string {
    return ifx String.begins_with(text, BYTE_ORDER_MARK) then after(text, BYTE_ORDER_MARK) else text;
}

text_until_after_version :: (text: string) -> string {
    rest := text_from_version(text);
    return ifx rest then slice(text, 0, text.count - after_line(rest).count) else "";
}

text_from_version :: (text: string) -> string {
    rest := after_comments(text);
    if !String.begins_with(rest, "#") return "";
    rest = String.trim_left(slice(rest, 1, rest.count - 1));
    return ifx String.begins_with(rest, "version") then rest else "";
}

after_line :: (text: string) -> string {
    line := slice(text, 0, text.count - after(text, "\n").count);
    comment := String.find_index_from_left(line, "/*");
    if comment < 0 || String.contains(slice(line, 0, comment), "//") return after(text, "\n");
    return after_line(after(slice(text, comment + 2, text.count - comment - 2), "*/"));
}

after_comments :: (text: string) -> string {
    rest := String.trim_left(text);
    if String.begins_with(rest, "//") return after_comments(after(rest, "\n"));
    if String.begins_with(rest, "/*") return after_comments(after(rest, "*/"));
    return rest;
}

after :: (text: string, mark: string) -> string {
    place := String.find_index_from_left(text, mark);
    if place < 0 return slice(text, text.count, 0);
    first := place + mark.count;
    return slice(text, first, text.count - first);
}

readable :: (messages: string, text: string, name: string) -> string {
    lines_in_text := 1;
    for 0..text.count - 1 if text[it] == #char "\n" && it < text.count - 1 lines_in_text += 1;
    builder: String_Builder;
    builder.allocator = temp;
    written := 0;
    for message: String.split(messages, "\n",, allocator = temp) {
        if !message || String.contains(message, "warning:") continue;
        if String.contains(message, "'mrkn_main' :") return tprint("%: it has no main().", name);
        shown := message;
        if String.begins_with(message, name) && message.count > name.count && message[name.count] == #char ":" {
            rest := slice(message, name.count + 1, message.count - name.count - 1);
            number, is_number, remainder := string_to_int(rest);
            if is_number shown = tprint("%:%%", name, min(number, lines_in_text), remainder);
        }
        if written print_to_builder(*builder, "\n");
        for OWN_NAMES shown = String.replace(shown, it.value, it.name,, allocator = temp);
        append(*builder, shown);
        written += 1;
    }
    return builder_to_string(*builder,, temp);
}

slice :: String.slice;

#import "Basic";
String :: #import "String";
compiler :: #import "mrknlib/shader_compiler";
