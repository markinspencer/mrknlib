#import "Basic";
#load "present.jai";

SDL :: struct {
    SDL_WindowFlags :: enum_flags { MINIMIZED; OCCLUDED; HIDDEN; RESIZABLE; }
    SDL_Window :: struct { flags: SDL_WindowFlags; }
    SDL_GetWindowFlags :: (window: *SDL_Window) -> SDL_WindowFlags { return window.flags; }
}

Rectangle     :: struct {}
Batch         :: struct {}
Triangle      :: struct {}
Mesh_Draw     :: struct {}
Mesh_Data     :: struct {}
Lit_Mesh_Data :: struct {}
Shader_Draws  :: struct {}
Square        :: struct {}

BENCH_DISTINCT :: false;
renderer: struct { retiring: bool; }

shutdown      :: () -> string { return ""; }
lost_meshes   :: (meshes: [] Mesh_Draw) -> string { return ""; }
lost_textures :: (batches: [] Batch) -> string { return ""; }
lost_shaders  :: (batches: [] Batch, draws: Shader_Draws) -> string { return ""; }

main :: () {
    for flags: SDL.SDL_WindowFlags.[.RESIZABLE, .MINIMIZED, .OCCLUDED, .HIDDEN] {
        window := SDL.SDL_Window.{flags};
        reaches_the_frame, reason := present(*window, 800, 600, .[0, 0, 0, 255]);
        print("% % %\n", flags, reaches_the_frame, reason);
    }
}
