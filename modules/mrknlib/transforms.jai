Vec2 :: struct {
    x, y: float32;
}

Transform2 :: struct {
    x_axis: Vec2 = .{1, 0};
    y_axis: Vec2 = .{0, 1};
    offset: Vec2;
}

Transform3 :: struct {
    x_axis: Vec3 = .{1, 0, 0};
    y_axis: Vec3 = .{0, 1, 0};
    z_axis: Vec3 = .{0, 0, 1};
    offset: Vec3;
}

translation :: (offset: Vec2) -> Transform2 {
    return .{offset = offset};
}

rotation :: (radians: float32) -> Transform2 {
    cosine := Math.cos(radians);
    sine := Math.sin(radians);
    return .{x_axis = .{cosine, sine}, y_axis = .{-sine, cosine}};
}

scaling :: (factors: Vec2) -> Transform2 {
    return .{x_axis = .{factors.x, 0}, y_axis = .{0, factors.y}};
}

compose :: (outer: Transform2, inner: Transform2) -> Transform2 {
    return .{
        map_vector(outer, inner.x_axis),
        map_vector(outer, inner.y_axis),
        transform_point(outer, inner.offset)
    };
}

transform_point :: (transform: Transform2, point: Vec2) -> Vec2 {
    return map_vector(transform, point, transform.offset);
}

inverse :: (transform: Transform2) -> Transform2, bool {
    determinant := cross(transform.x_axis, transform.y_axis);
    if determinant == 0 || !Math.is_finite(determinant) return .{}, false;

    result: Transform2;
    result.x_axis = .{cast(float32) (transform.y_axis.y / determinant),
                      cast(float32) (-transform.x_axis.y / determinant)};
    result.y_axis = .{cast(float32) (-transform.y_axis.x / determinant),
                      cast(float32) (transform.x_axis.x / determinant)};
    result.offset = .{cast(float32) (cross(transform.y_axis, transform.offset) / determinant),
                      cast(float32) (cross(transform.offset, transform.x_axis) / determinant)};

    rounded := cross(result.x_axis, result.y_axis);
    if rounded == 0 || !Math.is_finite(rounded) return .{}, false;
    if !Math.is_finite(result.offset.x) || !Math.is_finite(result.offset.y) return .{}, false;
    return result, true;
}

#scope_file

Math :: #import "Math";

map_vector :: (transform: Transform2, vector: Vec2, offset: Vec2 = .{}) -> Vec2 {
    x: float64 = vector.x;
    y: float64 = vector.y;
    return .{
        cast(float32) (x * transform.x_axis.x + y * transform.y_axis.x + offset.x),
        cast(float32) (x * transform.x_axis.y + y * transform.y_axis.y + offset.y)
    };
}

cross :: (a: Vec2, b: Vec2) -> float64 {
    return cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}
