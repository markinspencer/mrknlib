#load "native_probe.jai";

Vector3 :: struct {
    x, y, z: float32;
}

Transform3 :: struct {
    x, y, z, position: Vector3;
}

Mesh_Vertex :: struct {
    position: Vector3;
    u, v: float32;
}

Camera3D :: struct {
    fov_y: float32;
}

Texture2D :: struct {
    id: s64;
}

Image :: struct {
    data: [] u8;
    width, height: s64;
}

Bench_State :: struct {
    unpaced: bool;
}

RendererInfo :: struct {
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

load_texture_from_image :: (image: Image) -> Texture2D, string {
    native.work.copies += 1;
    native.work.copied_image_bytes += image.width * image.height * 4;
    return .{1}, "";
}

unload_texture :: (texture: Texture2D) -> bool {
    return true;
}

close_window :: () {
    closed = true;
}

window_should_close :: () -> bool {
    return closed;
}

renderer_info :: () -> RendererInfo {
    return .{active = !closed};
}
