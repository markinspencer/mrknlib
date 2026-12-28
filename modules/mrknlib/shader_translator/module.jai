#load "libraries.jai";
#load "handover.jai";
#load "messages.jai";

VALUE_REGISTERS :: u32.[0, 1];
DRAW_START_REGISTER :: 2;
TEXTURE_SPACE :: 1;
INPUT_SEMANTIC :: "TEXCOORD";

Draw_Start :: struct { first_vertex, first_instance: s32; }

Stage :: struct {
    words: [] u32;
    name: string;
}

Shader_Code :: struct {
    stages: [programs.STAGES] [] u8;
    reads_draw_start: bool;
}

translate :: (stages: [programs.STAGES] Stage) -> Shader_Code, error: string {
    code: Shader_Code;
    error := load_libraries();
    if error return code, error;
    texts: [programs.STAGES] string;
    defer for texts free(it);
    for stages {
        reason: string;
        texts[it_index], reason = write_hlsl(it.words, it_index == VERTEX);
        if reason return code, refusal(it_index, tprint("%: %", it.name, reason));
    }
    vertex := texts[VERTEX];
    texts[VERTEX], code.reads_draw_start = finish_vertex_stage(vertex, texts[FRAGMENT]);
    free(vertex);
    for texts {
        hlsl := with_place_on_every_line(it);
        messages: string;
        code.stages[it_index], messages = compile_hlsl(hlsl, PROFILES[it_index]);
        if code.stages[it_index].count continue;
        code.stages[it_index], messages = compile_hlsl(with_indexable_inputs(hlsl), PROFILES[it_index]);
        if code.stages[it_index].count continue;
        release(*code);
        return code, refusal(it_index, explain(messages, stages[it_index].name));
    }
    return code, "";
}

release :: (code: *Shader_Code) {
    for code.stages array_free(it);
    code.* = .{};
}

#scope_module

VERTEX :: 0;
FRAGMENT :: 1;

programs :: #import "mrknlib/shader_programs";
String :: #import "String";

#scope_file

#import "Basic";

PROFILES :: string.["vs_5_1", "ps_5_1"];

refusal :: (stage: s64, reason: string) -> error: string {
    return tprint("The % stage does not compile for Direct3D 12. %", programs.STAGE_NAMES[stage], reason);
}
