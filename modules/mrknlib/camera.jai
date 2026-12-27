Camera2D :: struct {
    offset: Vector2;
    target: Vector2;
    rotation: float32;
    zoom: float32 = 1;
}

Camera3D :: struct {
    position: Vector3;
    target: Vector3 = .{0, 0, -1};
    up: Vector3 = .{0, 1, 0};
    fov_y: float32 = Math.PI / 3;
    near: float32 = 0.1;
    far: float32 = 1000;
}

Ray :: struct {
    position: Vector3;
    direction: Vector3 = .{0, 0, -1};
}

get_world_to_screen_2d :: (position: Vector2, camera: Camera2D) -> Vector2 {
    cosine, sine := turn(camera.rotation);
    zoom := cast(float64) camera.zoom;
    target, offset := camera.target, camera.offset;
    shift_x, shift_y := shift_from_turn(cosine, sine, cast(float64) position.x - target.x, cast(float64) position.y - target.y);
    screen := narrow_point(
        sum_largest_first(position.x * zoom, -target.x * zoom, offset.x) + shift_x * zoom,
        sum_largest_first(position.y * zoom, -target.y * zoom, offset.y) + shift_y * zoom);
    return screen;
}

get_screen_to_world_2d :: (position: Vector2, camera: Camera2D) -> Vector2 {
    cosine, sine := turn(camera.rotation);
    zoom := cast(float64) camera.zoom;
    target, offset := camera.target, camera.offset;
    shift_x, shift_y := shift_from_turn(cosine, -sine, cast(float64) position.x - offset.x, cast(float64) position.y - offset.y);
    world := narrow_point(
        (sum_largest_first(position.x, target.x * zoom, -offset.x) + shift_x) / zoom,
        (sum_largest_first(position.y, target.y * zoom, -offset.y) + shift_y) / zoom);
    return world;
}

get_camera_matrix_2d :: (camera: Camera2D) -> Matrix, bool {
    cosine, sine := turn(camera.rotation);
    cosine *= camera.zoom;
    sine *= camera.zoom;
    target := camera.target;
    offset, ok := narrow_point(
        camera.offset.x - (target.x * cosine - target.y * sine),
        camera.offset.y - (target.x * sine + target.y * cosine));
    x_axis := Vector2.{cast(float32) cosine, cast(float32) sine};
    if !ok || !is_finite(x_axis) return matrix_identity(), false;
    return .{
        x_axis.x, -x_axis.y, 0, offset.x,
        x_axis.y, x_axis.x,  0, offset.y,
        0,        0,         1, 0,
        0,        0,         0, 1
    }, true;
}

camera_matrix :: (camera: Camera3D) -> Matrix, bool {
    axes, ok := view_axes(camera);
    if !ok return matrix_identity(), false;

    right, up, forward := narrow(axes.right), narrow(axes.up), narrow(axes.forward);
    eye := widen(camera.position);
    offset := narrow(.{-dot(axes.right, eye), -dot(axes.up, eye), dot(axes.forward, eye)});
    if !is_finite(offset) return matrix_identity(), false;
    return .{
        right.x,    right.y,    right.z,    offset.x,
        up.x,       up.y,       up.z,       offset.y,
        -forward.x, -forward.y, -forward.z, offset.z,
        0,          0,          0,          1
    }, true;
}

project_to_screen :: (camera: Camera3D, world: Vector3, size: Vector2) -> Vector2, bool {
    axes, ok := view_axes(camera);
    if !ok || !is_viewport(size) return .{}, false;

    path := widen(world) - widen(camera.position);
    depth := dot(path, axes.forward);
    if !(depth > 0) return .{}, false;

    middle_x, middle_y := middle(size);
    scale := pixels_at_unit_depth(camera, size) / depth;
    return narrow_point(middle_x + dot(path, axes.right) * scale, middle_y - dot(path, axes.up) * scale);
}

screen_to_ray :: (camera: Camera3D, screen: Vector2, size: Vector2) -> Ray, bool {
    axes, ok := view_axes(camera);
    if !ok || !is_viewport(size) || !is_finite(screen) return .{}, false;

    middle_x, middle_y := middle(size);
    direction := axes.right * (screen.x - middle_x) + axes.up * (middle_y - screen.y) +
        axes.forward * pixels_at_unit_depth(camera, size);
    return .{camera.position, narrow(unit(direction))}, true;
}

#scope_file

Math :: #import "Math";
#import "mrknlib/angles";

Wide3 :: struct {
    x, y, z: float64;
}

View_Axes :: struct {
    right, up, forward: Wide3;
}

operator + :: (a: Wide3, b: Wide3) -> Wide3 { return .{a.x + b.x, a.y + b.y, a.z + b.z}; }
operator - :: (a: Wide3, b: Wide3) -> Wide3 { return .{a.x - b.x, a.y - b.y, a.z - b.z}; }
operator * :: (v: Wide3, scalar: float64) -> Wide3 { return .{v.x * scalar, v.y * scalar, v.z * scalar}; }

shift_from_turn :: (cosine: float64, sine: float64, x: float64, y: float64) -> float64, float64 {
    return x * (cosine - 1) - y * sine, x * sine + y * (cosine - 1);
}

sum_largest_first :: (a: float64, b: float64, c: float64) -> float64 {
    if Math.abs(a) < Math.abs(b) && Math.abs(a) < Math.abs(c) return b + c + a;
    if Math.abs(b) < Math.abs(c) return a + c + b;
    return a + b + c;
}

view_axes :: (camera: Camera3D) -> View_Axes, bool {
    if !is_finite(camera.position) || !is_finite(camera.target) || !is_finite(camera.up) return .{}, false;
    if !(camera.fov_y > 0 && camera.fov_y < Math.PI) return .{}, false;
    if !(camera.near > 0 && camera.near < camera.far) || !Math.is_finite(camera.far) return .{}, false;

    forward := widen(camera.target) - widen(camera.position);
    right := cross(forward, widen(camera.up));
    if dot(right, right) == 0 return .{}, false;
    forward = unit(forward);
    right = unit(right);
    return .{right, cross(right, forward), forward}, true;
}

pixels_at_unit_depth :: (camera: Camera3D, size: Vector2) -> float64 {
    _, middle_y := middle(size);
    return middle_y / Math.tan(cast(float64) camera.fov_y * 0.5);
}

middle :: (size: Vector2) -> float64, float64 {
    return cast(float64) size.x * 0.5, cast(float64) size.y * 0.5;
}

is_viewport :: (size: Vector2) -> bool {
    return size.x > 0 && size.y > 0 && is_finite(size);
}

is_finite :: (v: Vector2) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y);
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

dot :: (a: Wide3, b: Wide3) -> float64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

cross :: (a: Wide3, b: Wide3) -> Wide3 {
    return .{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

unit :: (v: Wide3) -> Wide3 {
    return v * (1 / Math.sqrt(dot(v, v)));
}

widen :: (v: Vector3) -> Wide3 {
    return .{v.x, v.y, v.z};
}

narrow :: (v: Wide3) -> Vector3 {
    return .{cast(float32) v.x, cast(float32) v.y, cast(float32) v.z};
}

narrow_point :: (x: float64, y: float64) -> Vector2, bool {
    point := Vector2.{cast(float32) x, cast(float32) y};
    if !is_finite(point) return .{}, false;
    return point, true;
}
