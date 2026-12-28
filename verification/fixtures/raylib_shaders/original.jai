#load "scenes.jai";
#import "Extensions/Raylib";

c :: temp_c_string;

begin_drawing :: BeginDrawing;
end_drawing :: EndDrawing;
begin_shader_mode :: BeginShaderMode;
end_shader_mode :: EndShaderMode;
begin_texture_mode :: BeginTextureMode;
end_texture_mode :: EndTextureMode;
begin_mode_3d :: BeginMode3D;
end_mode_3d :: EndMode3D;
close_window :: CloseWindow;
clear_background :: ClearBackground;
draw_circle :: DrawCircle;
draw_rectangle :: DrawRectangle;
draw_rectangle_lines :: DrawRectangleLines;
draw_poly :: DrawPoly;
draw_cube :: DrawCubeV;
draw_sphere :: DrawSphereEx;
draw_cylinder :: DrawCylinder;
draw_texture :: DrawTexture;
load_target :: LoadRenderTexture;

draw_text :: (text: string, x: s32, y: s32, size: s32, color: Color) {
    DrawText(c(text), x, y, size, color);
}

draws_3d :: () -> bool {
    return true;
}

open_window :: (width: s32, height: s32, title: string) {
    SetTraceLogLevel(4);
    InitWindow(width, height, c(title));
}

shader_of :: (vertex: string, fragment: string) -> Shader {
    return LoadShader(ifx vertex then c(vertex) else null, c(fragment));
}

set_floats :: (shader: Shader, name: string, values: [] float32) {
    SetShaderValue(shader, GetShaderLocation(shader, c(name)), values.data, xx (values.count - 1));
}

set_triples :: (shader: Shader, name: string, values: [] s32) {
    INTEGER_TRIPLE :: 6;
    SetShaderValueV(shader, GetShaderLocation(shader, c(name)), values.data, INTEGER_TRIPLE, xx (values.count / 3));
}

set_second_texture :: (shader: Shader, name: string, texture: Texture2D) {
    SetShaderValueTexture(shader, GetShaderLocation(shader, c(name)), texture);
}

load_picture :: (name: string) -> Texture2D {
    return LoadTexture(c(tprint("%/%", resources, name)));
}

plain_texture :: (width: s32, height: s32, color: Color) -> Texture2D {
    return LoadTextureFromImage(GenImageColor(width, height, color));
}

turned: RenderTexture2D;

stored_from_the_top :: (target: RenderTexture2D) -> Texture2D {
    if !turned.id turned = LoadRenderTexture(WIDTH, HEIGHT);
    BeginTextureMode(turned);
    DrawTexture(target.texture, 0, 0, WHITE);
    EndTextureMode();
    return turned.texture;
}

save :: (name: string) {
    if ExportImage(LoadImageFromScreen(), c(tprint("%/%.png", output, name))) return;
    print("FAIL %\n", name);
    exit(1);
}

main :: () {
    run_scenes();
}
