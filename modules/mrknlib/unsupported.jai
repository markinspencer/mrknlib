create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                vertices: [] [5] float32, indices: [] u32, bounds: [3] float32) -> u64, string {
    return 0, UNSUPPORTED;
}

create_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                   width: s32, height: s32, pixels: [] u8, stride: s64) -> u64, string {
    return 0, UNSUPPORTED;
}

create_render_target :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                         width: s32, height: s32) -> u64, string {
    return 0, UNSUPPORTED;
}

mesh_bounds :: (id: u64) -> [3] float32, bool {
    return .{}, false;
}

texture_size :: (id: u64) -> s32, s32, bool {
    return 0, 0, false;
}

is_render_target :: (id: u64) -> bool { return false; }
release_texture :: (id: u64) -> bool { return false; }
release_mesh :: (id: u64) -> bool { return false; }
queue_texture :: (id: u64) {}
queue_mesh :: (id: u64) {}
discard_draws :: () {}

#scope_module

UNSUPPORTED :: "Direct3D 12 currently supports only clears. Build with mrkn_backend=vulkan for drawing.";

#scope_file

SDL :: #import "Extensions/SDL3";
