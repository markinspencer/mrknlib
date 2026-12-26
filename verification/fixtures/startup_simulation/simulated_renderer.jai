#load "native_probe.jai";

Vec3 :: struct {
    x, y, z: float32;
}

Transform3 :: struct {
    x, y, z, position: Vec3;
}

Mesh_Vertex :: struct {
    position: Vec3;
    u, v: float32;
}

Camera3 :: struct {
    fov_y: float32;
}

Texture :: struct {
    id: s64;
}

Bench_State :: struct {
    unpaced: bool;
}

Renderer_Info :: struct {
    active: bool;
}

state: Bench_State;
closed: bool;

bench_state :: () -> *Bench_State {
    return *state;
}

bench_native :: () -> *Native_State {
    return *native;
}

create_texture :: (width: s64, height: s64, pixels: [] u8) -> Texture, string {
    native.work.copies += 1;
    native.work.copied_image_bytes += width * height * 4;
    return .{1}, "";
}

release_texture :: (texture: Texture) -> bool {
    return true;
}

close_window :: () {
    closed = true;
}

window_should_close :: () -> bool {
    return closed;
}

renderer_info :: () -> Renderer_Info {
    return .{active = !closed};
}
