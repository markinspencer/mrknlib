get_spline_point_linear :: (start: Vector2, end: Vector2, t: float32) -> Vector2 {
    return start * (1 - t) + end * t;
}

get_spline_point_bezier_quadratic :: (p1: Vector2, c2: Vector2, p3: Vector2, t: float32) -> Vector2 {
    remaining := 1 - t;
    return p1 * (remaining * remaining) + c2 * (2 * remaining * t) + p3 * (t * t);
}

get_spline_point_bezier_cubic :: (p1: Vector2, c2: Vector2, c3: Vector2, p4: Vector2, t: float32) -> Vector2 {
    remaining := 1 - t;
    return p1 * (remaining * remaining * remaining) +
        c2 * (3 * remaining * remaining * t) +
        c3 * (3 * remaining * t * t) +
        p4 * (t * t * t);
}

get_spline_point_catmull_rom :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, t: float32) -> Vector2 {
    squared := t * t;
    cubed := squared * t;
    return p1 * ((2 * squared - cubed - t) / 2) +
        p2 * ((3 * cubed - 5 * squared + 2) / 2) +
        p3 * ((4 * squared - 3 * cubed + t) / 2) +
        p4 * ((cubed - squared) / 2);
}

get_spline_point_basis :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, t: float32) -> Vector2 {
    remaining := 1 - t;
    squared := t * t;
    cubed := squared * t;
    return p1 * (remaining * remaining * remaining / 6) +
        p2 * ((3 * cubed - 6 * squared + 4) / 6) +
        p3 * ((3 * squared - 3 * cubed + 3 * t + 1) / 6) +
        p4 * (cubed / 6);
}
