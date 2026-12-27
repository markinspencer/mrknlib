Camera2D :: struct {
    offset: Vector2;
    target: Vector2;
    rotation: float32;
    zoom: float32 = 1;
}

CameraProjection :: enum s32 {
    PERSPECTIVE;
    ORTHOGRAPHIC;
}

Camera3D :: struct {
    position: Vector3;
    target: Vector3;
    up: Vector3 = .{0, 1, 0};
    fovy: float32 = 45;
    projection: CameraProjection = .PERSPECTIVE;
}

Camera :: Camera3D;

Ray :: struct {
    position: Vector3;
    direction: Vector3;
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

set_clip_planes :: (near: float64, far: float64) -> bool, string {
    if !(near > 0 && near < far) || !Math.is_finite(far) return false, "The clip planes must be finite and satisfy 0 < near < far.";
    frame.clip_planes = .{near, far};
    return true, "";
}

get_camera_matrix :: (camera: Camera3D) -> Matrix, bool {
    axes, error := camera_axes(camera);
    if error return matrix_identity(), false;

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

get_camera_view_matrix :: (camera: *Camera3D) -> Matrix, bool {
    return get_camera_matrix(camera.*);
}

get_camera_projection_matrix :: (camera: *Camera3D, aspect: float32) -> Matrix, bool {
    if lens_error(camera.*) || !(aspect > 0) return matrix_identity(), false;

    planes := frame.clip_planes;
    if camera.projection == .PERSPECTIVE return matrix_perspective(camera.fovy * RADIANS, aspect, planes.near, planes.far);
    top := camera.fovy * 0.5;
    right := cast(float64) top * aspect;
    return matrix_ortho(-right, right, -top, top, planes.near, planes.far);
}

get_world_to_screen :: (position: Vector3, camera: Camera3D) -> Vector2, bool {
    return get_world_to_screen(position, camera, get_screen_width(), get_screen_height());
}

get_world_to_screen :: (position: Vector3, camera: Camera3D, width: int, height: int) -> Vector2, bool {
    axes, error := camera_axes(camera);
    if error || width <= 0 || height <= 0 return .{}, false;

    path := widen(position) - widen(camera.position);
    view := widen(camera.target) - widen(camera.position);
    depth := dot(path, view) / Math.sqrt(dot(view, view));
    pixels := pixels_per_unit(camera, height);
    if camera.projection == .PERSPECTIVE {
        if depth == 0 return .{}, false;
        pixels /= depth;
    }
    screen, ok := narrow_point(width * 0.5 + dot(path, axes.right) * pixels, height * 0.5 - dot(path, axes.up) * pixels);
    return screen, ok && depth > 0;
}

get_screen_to_world_ray :: (position: Vector2, camera: Camera3D) -> Ray, bool {
    return get_screen_to_world_ray(position, camera, get_screen_width(), get_screen_height());
}

get_screen_to_world_ray :: (position: Vector2, camera: Camera3D, width: int, height: int) -> Ray, bool {
    axes, error := camera_axes(camera);
    if error || width <= 0 || height <= 0 || !is_finite(position) return .{}, false;

    from_middle := axes.right * (position.x - width * 0.5) + axes.up * (height * 0.5 - position.y);
    pixels := pixels_per_unit(camera, height);
    if camera.projection == .PERSPECTIVE return .{camera.position, narrow(unit(from_middle + axes.forward * pixels))}, true;

    start := narrow(widen(camera.position) + from_middle * (1 / pixels) + axes.forward * frame.clip_planes.near);
    if !is_finite(start) return .{}, false;
    return .{start, narrow(axes.forward)}, true;
}

#scope_module

Camera_Axes :: struct {
    right, up, forward: Direction;
}

camera_axes :: (camera: Camera3D) -> Camera_Axes, error: string {
    if !is_finite(camera.position) || !is_finite(camera.target) || !is_finite(camera.up) {
        return .{}, "Camera position, target and up must be finite.";
    }
    error := lens_error(camera);
    if error return .{}, error;

    forward := widen(camera.target) - widen(camera.position);
    if dot(forward, forward) == 0 return .{}, "Camera position and target must differ.";
    right := cross(forward, widen(camera.up));
    if dot(right, right) == 0 return .{}, "Camera up must be nonzero and not parallel to the viewing direction.";
    forward = unit(forward);
    right = unit(right);
    return .{right, cross(right, forward), forward}, "";
}

half_pictures_per_unit :: (camera: Camera3D) -> float64 {
    if camera.projection == .ORTHOGRAPHIC return 2.0 / camera.fovy;
    return 1.0 / Math.tan(camera.fovy * RADIANS * 0.5);
}

#scope_file

Math :: #import "Math";
#import "mrknlib/angles";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

RADIANS :: Math.PI64 / 180;

operator + :: (a: Direction, b: Direction) -> Direction { return .{a.x + b.x, a.y + b.y, a.z + b.z}; }
operator - :: (a: Direction, b: Direction) -> Direction { return .{a.x - b.x, a.y - b.y, a.z - b.z}; }
operator * :: (v: Direction, scalar: float64) -> Direction { return .{v.x * scalar, v.y * scalar, v.z * scalar}; }

shift_from_turn :: (cosine: float64, sine: float64, x: float64, y: float64) -> float64, float64 {
    return x * (cosine - 1) - y * sine, x * sine + y * (cosine - 1);
}

sum_largest_first :: (a: float64, b: float64, c: float64) -> float64 {
    if Math.abs(a) < Math.abs(b) && Math.abs(a) < Math.abs(c) return b + c + a;
    if Math.abs(b) < Math.abs(c) return a + c + b;
    return a + b + c;
}

lens_error :: (camera: Camera3D) -> string {
    if camera.projection == {
        case .PERSPECTIVE;
            if !(camera.fovy > 0 && camera.fovy < 180) return "fovy of a perspective camera must be between 0 and 180 degrees.";
        case .ORTHOGRAPHIC;
            if !(camera.fovy > 0) || !Math.is_finite(camera.fovy) return "fovy of an orthographic camera must be finite and above 0.";
        case;
            return "Use the values of CameraProjection.";
    }
    return "";
}

pixels_per_unit :: (camera: Camera3D, height: int) -> float64 {
    return height * 0.5 * half_pictures_per_unit(camera);
}

is_finite :: (v: Vector2) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y);
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

dot :: (a: Direction, b: Direction) -> float64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

cross :: (a: Direction, b: Direction) -> Direction {
    return .{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

unit :: (v: Direction) -> Direction {
    length := Math.sqrt(dot(v, v));
    return .{v.x / length, v.y / length, v.z / length};
}

widen :: (v: Vector3) -> Direction {
    return .{v.x, v.y, v.z};
}

narrow :: (v: Direction) -> Vector3 {
    return .{cast(float32) v.x, cast(float32) v.y, cast(float32) v.z};
}

narrow_point :: (x: float64, y: float64) -> Vector2, bool {
    point := Vector2.{cast(float32) x, cast(float32) y};
    if !is_finite(point) return .{}, false;
    return point, true;
}
