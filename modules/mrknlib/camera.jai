Camera2 :: struct {
    center: Vec2;
    zoom: float32 = 1;
    rotation: float32;
    offset: Vec2;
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

Ray :: struct {
    position: Vec3;
    direction: Vec3 = .{0, 0, -1};
}

world_to_screen :: (camera: Camera2, world: Vec2, size: Vec2) -> Vec2, bool {
    view, ok := view_of(camera, size);
    if !ok return .{}, false;

    center := camera.center;
    shift_x, shift_y := shift_from_turn(view.cosine, view.sine, cast(float64) world.x - center.x, cast(float64) world.y - center.y);
    return narrow_point(
        sum_largest_first(world.x * view.zoom, -center.x * view.zoom, view.anchor_x) + shift_x * view.zoom,
        sum_largest_first(world.y * view.zoom, -center.y * view.zoom, view.anchor_y) + shift_y * view.zoom);
}

screen_to_world :: (camera: Camera2, screen: Vec2, size: Vec2) -> Vec2, bool {
    view, ok := view_of(camera, size);
    if !ok return .{}, false;

    center := camera.center;
    shift_x, shift_y := shift_from_turn(view.cosine, -view.sine, screen.x - view.anchor_x, screen.y - view.anchor_y);
    return narrow_point(
        (sum_largest_first(screen.x, center.x * view.zoom, -view.anchor_x) + shift_x) / view.zoom,
        (sum_largest_first(screen.y, center.y * view.zoom, -view.anchor_y) + shift_y) / view.zoom);
}

camera_matrix :: (camera: Camera2, size: Vec2) -> Matrix, bool {
    view, ok := view_of(camera, size);
    if !ok return .{}, false;

    cosine := cast(float32) (view.cosine * view.zoom);
    sine := cast(float32) (view.sine * view.zoom);
    center := camera.center;
    offset: Vec2;
    offset, ok = narrow_point(
        view.anchor_x - (center.x * view.cosine - center.y * view.sine) * view.zoom,
        view.anchor_y - (center.x * view.sine + center.y * view.cosine) * view.zoom);
    if !ok return .{}, false;
    return .{x_axis = .{cosine, sine, 0, 0}, y_axis = .{-sine, cosine, 0, 0}, offset = .{offset.x, offset.y, 0, 1}}, true;
}

camera_matrix :: (camera: Camera3) -> Matrix, bool {
    axes, ok := view_axes(camera);
    if !ok return .{}, false;

    right, up, forward := narrow(axes.right), narrow(axes.up), narrow(axes.forward);
    eye := widen(camera.position);
    offset := narrow(.{-dot(axes.right, eye), -dot(axes.up, eye), dot(axes.forward, eye)});
    if !is_finite(offset) return .{}, false;
    return .{
        .{right.x, up.x, -forward.x, 0},
        .{right.y, up.y, -forward.y, 0},
        .{right.z, up.z, -forward.z, 0},
        .{offset.x, offset.y, offset.z, 1}
    }, true;
}

project_to_screen :: (camera: Camera3, world: Vec3, size: Vec2) -> Vec2, bool {
    axes, ok := view_axes(camera);
    if !ok || !is_viewport(size) return .{}, false;

    path := widen(world) - widen(camera.position);
    depth := dot(path, axes.forward);
    if !(depth > 0) return .{}, false;

    middle_x, middle_y := middle(size);
    scale := pixels_at_unit_depth(camera, size) / depth;
    return narrow_point(middle_x + dot(path, axes.right) * scale, middle_y - dot(path, axes.up) * scale);
}

screen_to_ray :: (camera: Camera3, screen: Vec2, size: Vec2) -> Ray, bool {
    axes, ok := view_axes(camera);
    if !ok || !is_viewport(size) || !is_finite(screen) return .{}, false;

    middle_x, middle_y := middle(size);
    direction := axes.right * (screen.x - middle_x) + axes.up * (middle_y - screen.y) +
        axes.forward * pixels_at_unit_depth(camera, size);
    return .{camera.position, narrow(unit(direction))}, true;
}

#scope_file

Math :: #import "Math";

View2 :: struct {
    cosine, sine, zoom: float64;
    anchor_x, anchor_y: float64;
}

Wide3 :: struct {
    x, y, z: float64;
}

View_Axes :: struct {
    right, up, forward: Wide3;
}

operator + :: (a: Wide3, b: Wide3) -> Wide3 { return .{a.x + b.x, a.y + b.y, a.z + b.z}; }
operator - :: (a: Wide3, b: Wide3) -> Wide3 { return .{a.x - b.x, a.y - b.y, a.z - b.z}; }
operator * :: (v: Wide3, scalar: float64) -> Wide3 { return .{v.x * scalar, v.y * scalar, v.z * scalar}; }

view_of :: (camera: Camera2, size: Vec2) -> View2, bool {
    if !(camera.zoom > 0) || !Math.is_finite(camera.zoom) || !is_viewport(size) return .{}, false;

    middle_x, middle_y := middle(size);
    return .{
        cosine = Math.cos(cast(float64) camera.rotation),
        sine = Math.sin(cast(float64) camera.rotation),
        zoom = camera.zoom,
        anchor_x = middle_x + camera.offset.x,
        anchor_y = middle_y + camera.offset.y
    }, true;
}

shift_from_turn :: (cosine: float64, sine: float64, x: float64, y: float64) -> float64, float64 {
    return x * (cosine - 1) - y * sine, x * sine + y * (cosine - 1);
}

sum_largest_first :: (a: float64, b: float64, c: float64) -> float64 {
    if Math.abs(a) < Math.abs(b) && Math.abs(a) < Math.abs(c) return b + c + a;
    if Math.abs(b) < Math.abs(c) return a + c + b;
    return a + b + c;
}

view_axes :: (camera: Camera3) -> View_Axes, bool {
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

pixels_at_unit_depth :: (camera: Camera3, size: Vec2) -> float64 {
    _, middle_y := middle(size);
    return middle_y / Math.tan(cast(float64) camera.fov_y * 0.5);
}

middle :: (size: Vec2) -> float64, float64 {
    return cast(float64) size.x * 0.5, cast(float64) size.y * 0.5;
}

is_viewport :: (size: Vec2) -> bool {
    return size.x > 0 && size.y > 0 && is_finite(size);
}

is_finite :: (v: Vec2) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y);
}

is_finite :: (v: Vec3) -> bool {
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

widen :: (v: Vec3) -> Wide3 {
    return .{v.x, v.y, v.z};
}

narrow :: (v: Wide3) -> Vec3 {
    return .{cast(float32) v.x, cast(float32) v.y, cast(float32) v.z};
}

narrow_point :: (x: float64, y: float64) -> Vec2, bool {
    point := Vec2.{cast(float32) x, cast(float32) y};
    if !is_finite(point) return .{}, false;
    return point, true;
}
