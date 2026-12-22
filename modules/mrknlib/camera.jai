Camera2 :: struct {
    center: Vec2;
    zoom: float32 = 1;
}

Vec3 :: struct {
    x, y, z: float32;
}

Camera3 :: struct {
    position: Vec3;
    target: Vec3 = .{0, 0, -1};
    up: Vec3 = .{0, 1, 0};
    fov_y: float32 = Math.PI / 3;
    near: float32 = 0.1;
    far: float32 = 1000;
}

world_to_screen :: (camera: Camera2, world: Vec2, size: Vec2) -> Vec2, bool {
    if !valid_view(camera, size) return .{}, false;

    zoom: float64 = camera.zoom;
    return camera_point(
        sum_largest_first(world.x * zoom, -camera.center.x * zoom, cast(float64) size.x * 0.5),
        sum_largest_first(world.y * zoom, -camera.center.y * zoom, cast(float64) size.y * 0.5));
}

screen_to_world :: (camera: Camera2, screen: Vec2, size: Vec2) -> Vec2, bool {
    if !valid_view(camera, size) return .{}, false;

    zoom: float64 = camera.zoom;
    return camera_point(
        sum_largest_first(screen.x, camera.center.x * zoom, -cast(float64) size.x * 0.5) / zoom,
        sum_largest_first(screen.y, camera.center.y * zoom, -cast(float64) size.y * 0.5) / zoom);
}

#scope_file

Math :: #import "Math";

valid_view :: (camera: Camera2, size: Vec2) -> bool {
    return camera.zoom > 0 && Math.is_finite(camera.zoom) &&
        size.x > 0 && size.y > 0 && Math.is_finite(size.x) && Math.is_finite(size.y);
}

sum_largest_first :: (a: float64, b: float64, c: float64) -> float64 {
    if Math.abs(a) < Math.abs(b) && Math.abs(a) < Math.abs(c) return b + c + a;
    if Math.abs(b) < Math.abs(c) return a + c + b;
    return a + b + c;
}

camera_point :: (x: float64, y: float64) -> Vec2, bool {
    result := Vec2.{cast(float32) x, cast(float32) y};
    if !Math.is_finite(result.x) || !Math.is_finite(result.y) return .{}, false;
    return result, true;
}
