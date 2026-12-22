create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                vertices: [] [5] float32, indices: [] u32, bounds: [3] float32) -> u64, string {
    return 0, UNSUPPORTED;
}

mesh_bounds :: (id: u64) -> [3] float32, bool {
    return .{}, false;
}

release_mesh :: (id: u64) -> bool { return false; }
queue_mesh :: (id: u64) {}

#scope_module

UNSUPPORTED :: "Direct3D 12 does not support 3D drawing yet. Build with mrkn_backend=vulkan for 3D.";

#scope_file

SDL :: #import "Extensions/SDL3";
