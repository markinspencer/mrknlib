# Points on spline curves

These calls return a `Vector2` on a curve. They allocate nothing and work without
a window. `t` runs from 0 at the start of the curve to 1 at its end.
Values outside that range continue the same curve, as in raylib. They are not
clamped.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    for 0..4 print("%\n", get_spline_point_bezier_quadratic(.{0, 0}, .{2, 4}, .{4, 0}, it / 4.0));
}
```

This prints `{0, 0}`, `{1, 1.5}`, `{2, 2}`, `{3, 1.5}` and `{4, 0}`.

## Curves

| Call | Points in order |
| --- | --- |
| `get_spline_point_linear(start, end, t)` | The two ends of a straight line. |
| `get_spline_point_bezier_quadratic(p1, c2, p3, t)` | The curve starts at `p1` and ends at `p3`. It bends towards `c2` without reaching it. |
| `get_spline_point_bezier_cubic(p1, c2, c3, p4, t)` | The curve leaves `p1` towards `c2` and arrives at `p4` from `c3`. |
| `get_spline_point_catmull_rom(p1, p2, p3, p4, t)` | The curve runs from `p2` to `p3`. `p1` and `p4` set its direction. |
| `get_spline_point_basis(p1, p2, p3, p4, t)` | A B-spline. The curve runs near `p2` and `p3` and usually touches none of the points. |

For a longer Catmull-Rom or B-spline path, move along the list one point at a
time. Points 0 to 3 give the first span and points 1 to 4 the next. The spans
join without a corner.

Equal steps of `t` do not give equal distances along a curve.

A NaN or infinite input carries through to the result.

The names and the order of the points are raylib's, written in lower case with
underscores. Results can differ from raylib in the last digits. Catmull-Rom points
near the `float32` limit stay finite here and overflow in raylib.

See the [spline scenario](../../verification/scenarios/splines.md) for the checks.
