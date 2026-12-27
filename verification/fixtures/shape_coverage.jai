#import "Basic";
#import "Math";
#import "Random";
#import "mrknlib";
state :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);

SIZE :: 160;
SUBPIXELS :: 256;
INK :: Color.{200, 100, 50, 128};

counts: [SIZE * SIZE] s32;
colors: [SIZE * SIZE] [4] float64;
shape_name: string;

fail :: (message: string, args: ..Any) {
    print("FAIL % %\n", shape_name, tprint(message, ..args));
    exit(1);
}

begin_shape :: (name: string) {
    shape_name = name;
    state.release_frame_storage();
    state.frame.active = 1;
    state.frame.stage = .DRAWING;
    state.frame.width = SIZE;
    state.frame.height = SIZE;
    state.frame.batch_limit = 0xffffffff;
}

drawn :: (call: Code) #expand {
    ok, error := #insert call;
    if !ok fail("was rejected with '%'", error);
}

rasterize :: () {
    memset(counts.data, 0, size_of(type_of(counts)));
    for quad: state.frame.rectangles for triangle: 0..1 {
        corners: [3] state.backend.Vertex;
        for * corners it.* = quad[triangle * 3 + it_index];
        rasterize(corners);
    }
}

rasterize :: (corners: [3] state.backend.Vertex) {
    x, y: [3] s64;
    for corners {
        x[it_index] = cast(s64) floor((cast(float64) it.position[0] + 1) * (SIZE / 2 * SUBPIXELS) + 0.5);
        y[it_index] = cast(s64) floor((cast(float64) it.position[1] + 1) * (SIZE / 2 * SUBPIXELS) + 0.5);
    }
    area := (x[1] - x[0]) * (y[2] - y[0]) - (y[1] - y[0]) * (x[2] - x[0]);
    if area == 0 return;
    order := ifx area > 0 then s64.[0, 1, 2] else s64.[0, 2, 1];
    left, right := pixel_range(x);
    top, bottom := pixel_range(y);
    for row: top..bottom for column: left..right {
        px, py := column * SUBPIXELS + SUBPIXELS / 2, row * SUBPIXELS + SUBPIXELS / 2;
        weights: [3] s64;
        inside := true;
        for 0..2 {
            a, b := order[(it + 1) % 3], order[(it + 2) % 3];
            dx, dy := x[b] - x[a], y[b] - y[a];
            weight := dx * (py - y[a]) - dy * (px - x[a]);
            top_or_left := dy < 0 || (dy == 0 && dx > 0);
            if weight < 0 || (weight == 0 && !top_or_left) inside = false;
            weights[order[it]] = weight;
        }
        if !inside continue;
        circle := corners[0].bounds;
        if circle[2] > 0 {
            distance := sqrt(square(column + 0.5 - circle[0]) + square(row + 0.5 - circle[1]));
            if distance >= circle[2] || distance < circle[3] continue;
        }
        index := row * SIZE + column;
        counts[index] += 1;
        for channel: 0..3 {
            mixed: float64;
            for corner: 0..2 mixed += cast(float64) corners[corner].color[channel] * weights[corner];
            colors[index][channel] = mixed / abs(area);
        }
    }
}

pixel_range :: (corners: [3] s64) -> s64, s64 {
    low := min(corners[0], min(corners[1], corners[2])) / SUBPIXELS - 1;
    high := max(corners[0], max(corners[1], corners[2])) / SUBPIXELS + 1;
    return max(low, 0), min(high, SIZE - 1);
}

square :: (value: float64) -> float64 {
    return value * value;
}

expect_area :: (shape: $T, margin: float64, depth: (T, float64, float64) -> float64) {
    rasterize();
    for row: 0..SIZE-1 for column: 0..SIZE-1 {
        count := counts[row * SIZE + column];
        expected := depth(shape, column + 0.5, row + 0.5);
        if count > 1 fail("drew pixel (%, %) % times, %", column, row, count, shape);
        if expected > margin && count == 0 fail("left out pixel (%, %), % inside, %", column, row, expected, shape);
        if expected < -margin && count fail("drew pixel (%, %), % outside, %", column, row, -expected, shape);
    }
}

Outline :: enum { FILLED; THIN; THICK; }

Piece :: struct {
    x, y: float64;
    inner, outer: float64;
    start, end: float64;
    outline: Outline;
    thick: float64;
}

outline_depth :: (outline: Outline, thick: float64, depth: float64) -> float64 {
    if #complete outline == {
        case .FILLED; return depth;
        case .THIN;   return ifx depth >= 0 then 0.7 - depth else min(0.7 + depth, 0);
        case .THICK;  return ifx thick >= 0 then min(depth, thick - depth) else min(-depth, depth - thick);
    }
}

piece_depth :: (piece: Piece, x: float64, y: float64) -> float64 {
    across, down := x - piece.x, y - piece.y;
    distance := sqrt(across * across + down * down);
    depth := piece.outer - distance;
    if piece.inner > 0 depth = min(depth, distance - piece.inner);
    sweep := piece.end - piece.start;
    if sweep == 360 && (piece.outline != .THICK || piece.thick < 0) return outline_depth(piece.outline, piece.thick, depth);

    start_x, start_y := cos(piece.start * PI64 / 180), sin(piece.start * PI64 / 180);
    end_x, end_y := cos(piece.end * PI64 / 180), sin(piece.end * PI64 / 180);
    first, last := down * start_x - across * start_y, across * end_y - down * end_x;
    within := ifx sweep <= 180 then min(first, last) else max(first, last);
    sides_end_at_center := piece.outline == .THIN || (piece.inner > 0 && piece.thick > 0);
    if sides_end_at_center {
        nearest := min(ifx across * start_x + down * start_y > 0 then abs(first) else distance,
                       ifx across * end_x + down * end_y > 0 then abs(last) else distance);
        within = ifx within >= 0 then nearest else -nearest;
    }
    depth = min(depth, within);
    if piece.outline != .THICK || piece.thick > 0 || within >= 0 return outline_depth(piece.outline, piece.thick, depth);

    highest := piece.outer - piece.thick;
    start_along, end_along := across * start_x + down * start_y, across * end_x + down * end_y;
    start_cap := min(first - piece.thick, highest - start_along);
    end_cap := min(last - piece.thick, highest - end_along);
    if !piece.inner && sweep <= 180 return min(-depth, min(start_cap, end_cap));

    lowest := max(piece.inner + piece.thick, 0.0);
    start_cap = min(start_cap, min(start_along - lowest, -piece.thick - first));
    end_cap = min(end_cap, min(end_along - lowest, -piece.thick - last));
    return min(-depth, max(start_cap, end_cap));
}

random_between :: (low: float64, high: float64) -> float32 {
    return cast(float32) random_get_within_range(cast(float32) low, cast(float32) high);
}

random_piece :: (inner: bool) -> Piece {
    start := random_between(-360, 360);
    sweep := ifx random_get() % 4 == 0 then 360.0 else cast(float64) random_between(5, 355);
    if random_get() % 4 == 0 sweep = random_between(330, 359.5);
    if random_get() % 3 == 0 {
        start = 90 * cast(float32) (random_get() % 4);
        sweep = 90 * cast(float64) (1 + random_get() % 4);
    }
    outer := random_between(20, 60);
    return .{
        x = random_between(60, 100), y = random_between(60, 100),
        inner = ifx inner then random_between(4, outer - 6) else 0, outer = outer,
        start = start, end = cast(float32) (start + sweep)
    };
}

check_filled_pieces :: () {
    for 1..400 {
        piece := random_piece(inner = false);
        begin_shape("draw_circle_sector");
        drawn(draw_circle_sector(.{xx piece.x, xx piece.y}, xx piece.outer, xx piece.start, xx piece.end, 0, INK));
        expect_area(piece, 0.55, piece_depth);

        piece = random_piece(inner = true);
        begin_shape("draw_ring");
        drawn(draw_ring(.{xx piece.x, xx piece.y}, xx piece.inner, xx piece.outer, xx piece.end, xx piece.start, 0, INK));
        expect_area(piece, 0.55, piece_depth);
    }
    print("Sectors and rings\n");
}

random_thickness :: (most: float64) -> float32 {
    thick := random_between(1, most);
    return ifx random_get() % 2 then thick else -thick;
}

check_piece_outlines :: () {
    for 1..600 {
        reset_temporary_storage();
        piece := random_piece(inner = it % 2 == 0);
        center := Vector2.{xx piece.x, xx piece.y};
        inner, outer, start, end := cast(float32) piece.inner, cast(float32) piece.outer, cast(float32) piece.start, cast(float32) piece.end;
        name := ifx inner > 0 then "draw_ring_lines" else "draw_circle_sector_lines";

        piece.outline = .THIN;
        begin_shape(name);
        if inner > 0 drawn(draw_ring_lines(center, inner, outer, start, end, 180, INK));
        else drawn(draw_circle_sector_lines(center, outer, start, end, 180, INK));
        expect_area(piece, 0.4, piece_depth);

        piece.outline = .THICK;
        for segments: s32.[0, 1, 120] {
            thick := random_thickness(ifx segments == 120 then 4.0 else 16.0);
            piece.thick = thick;
            begin_shape(name);
            if inner > 0 drawn(draw_ring_lines(center, inner, outer, start, end, segments, thick, INK));
            else drawn(draw_circle_sector_lines(center, outer, start, end, segments, thick, INK));
            expect_area(piece, ifx segments == 120 && outer >= 30 then 0.6 else SIZE, piece_depth);
        }
    }
    print("Sector and ring outlines\n");
}

Polygon :: struct {
    corners: [..] Vector2;
    outline: Outline;
    thick: float64;
}

polygon_depth :: (polygon: Polygon, x: float64, y: float64) -> float64 {
    count := polygon.corners.count;
    area: float64;
    for polygon.corners area += cross(it, polygon.corners[(it_index + 1) % count]);
    depth: float64 = FLOAT32_INFINITY;
    for a: polygon.corners {
        b := polygon.corners[(it_index + 1) % count];
        along_x, along_y := cast(float64) b.x - a.x, cast(float64) b.y - a.y;
        side := (along_x * (y - a.y) - along_y * (x - a.x)) / sqrt(along_x * along_x + along_y * along_y);
        depth = min(depth, ifx area > 0 then side else -side);
    }
    return outline_depth(polygon.outline, polygon.thick, depth);
}

random_triangle :: () -> Polygon {
    polygon: Polygon;
    polygon.corners.allocator = temp;
    array_resize(*polygon.corners, 3);
    using polygon;
    while abs(cross(corners[1] - corners[0], corners[2] - corners[0])) <= 2000 {
        for * corners it.* = .{random_between(10, 150), random_between(10, 150)};
    }
    return polygon;
}

regular_polygon :: (center: Vector2, sides: s64, radius: float64, degrees: float64) -> Polygon {
    polygon: Polygon;
    polygon.corners.allocator = temp;
    for 0..sides-1 {
        angle := (degrees + 360.0 * it / sides) * PI64 / 180;
        array_add(*polygon.corners, .{xx (center.x + cos(angle) * radius), xx (center.y + sin(angle) * radius)});
    }
    return polygon;
}

check_filled_polygons :: () {
    for 1..300 {
        reset_temporary_storage();
        polygon := random_triangle();
        begin_shape("draw_triangle");
        drawn(draw_triangle(polygon.corners[0], polygon.corners[1], polygon.corners[2], INK));
        expect_area(polygon, 0.02, polygon_depth);

        sides := cast(s32) (3 + random_get() % 10);
        center := Vector2.{random_between(60, 100), random_between(60, 100)};
        radius, degrees := random_between(15, 55), random_between(-360, 360);
        polygon = regular_polygon(center, sides, radius, degrees);
        begin_shape("draw_poly");
        drawn(draw_poly(center, sides, radius, degrees, INK));
        expect_area(polygon, 0.02, polygon_depth);
        begin_shape("draw_triangle_fan");
        drawn(draw_triangle_fan(polygon.corners, INK));
        expect_area(polygon, 0.02, polygon_depth);
    }

    square := Polygon.{};
    square.corners.allocator = temp;
    array_add(*square.corners, .{20, 30}, .{60, 30}, .{60, 70}, .{20, 70});
    begin_shape("draw_triangle_strip");
    drawn(draw_triangle_strip(.[.{20, 30}, .{20, 70}, .{40, 30}, .{40, 70}, .{60, 30}, .{60, 70}], INK));
    expect_area(square, 0, polygon_depth);
    print("Triangles, fans, strips and polygons\n");
}

Rounded :: struct {
    rec: Rectangle;
    radius: float64;
    outline: Outline;
    thick: float64;
}

rounded_depth :: (rounded: Rounded, x: float64, y: float64) -> float64 {
    rec := rounded.rec;
    across := abs(x - rec.x - rec.width / 2) - rec.width / 2 + rounded.radius;
    down := abs(y - rec.y - rec.height / 2) - rec.height / 2 + rounded.radius;
    outside := sqrt(square(max(across, 0)) + square(max(down, 0)));
    return outline_depth(rounded.outline, rounded.thick, rounded.radius - outside - min(max(across, down), 0));
}

Ellipse :: struct {
    center: Vector2;
    across, down: float64;
    outline: Outline;
    thick: float64;
}

ellipse_depth :: (ellipse: Ellipse, x: float64, y: float64) -> float64 {
    ratio := sqrt(square((x - ellipse.center.x) / ellipse.across) + square((y - ellipse.center.y) / ellipse.down));
    return outline_depth(ellipse.outline, ellipse.thick, (1 - ratio) * min(ellipse.across, ellipse.down));
}

random_rectangle :: () -> Rectangle {
    return .{random_between(5, 60), random_between(5, 60), random_between(12, 90), random_between(12, 90)};
}

check_polygon_outlines :: () {
    for 1..400 {
        reset_temporary_storage();
        polygon := random_triangle();
        a, b, c := polygon.corners[0], polygon.corners[1], polygon.corners[2];
        polygon.outline = .THIN;
        begin_shape("draw_triangle_lines");
        drawn(draw_triangle_lines(a, b, c, INK));
        expect_area(polygon, 0.4, polygon_depth);
        polygon.outline = .THICK;
        polygon.thick = random_thickness(30);
        begin_shape("draw_triangle_lines");
        drawn(draw_triangle_lines(a, b, c, xx polygon.thick, INK));
        expect_area(polygon, 0.02, polygon_depth);

        sides := cast(s32) (3 + random_get() % 10);
        center := Vector2.{random_between(60, 100), random_between(60, 100)};
        radius, degrees := random_between(15, 45), random_between(-360, 360);
        polygon = regular_polygon(center, sides, radius, degrees);
        polygon.outline = .THIN;
        begin_shape("draw_poly_lines");
        drawn(draw_poly_lines(center, sides, radius, degrees, INK));
        expect_area(polygon, 0.4, polygon_depth);
        polygon.outline = .THICK;
        polygon.thick = random_thickness(20);
        begin_shape("draw_poly_lines");
        drawn(draw_poly_lines(center, sides, radius, degrees, xx polygon.thick, INK));
        expect_area(polygon, 0.02, polygon_depth);
    }
    print("Triangle and polygon outlines\n");
}

check_filled_curves :: () {
    for 1..300 {
        rounded := Rounded.{rec = random_rectangle()};
        roundness := random_between(0, 1.2);
        rounded.radius = cast(float64) min(rounded.rec.width, rounded.rec.height) * min(roundness, 1.0) / 2;
        begin_shape("draw_rectangle_rounded");
        drawn(draw_rectangle_rounded(rounded.rec, roundness, 0, INK));
        expect_area(rounded, 0.55, rounded_depth);

        ellipse := Ellipse.{center = .{random_between(60, 100), random_between(60, 100)},
                             across = random_between(10, 55), down = random_between(10, 55)};
        begin_shape("draw_ellipse");
        drawn(draw_ellipse(ellipse.center, xx ellipse.across, xx ellipse.down, INK));
        expect_area(ellipse, 0.3, ellipse_depth);
    }
    print("Rounded rectangles and ellipses\n");
}

ellipse_outline_depth :: (ellipse: Ellipse, x: float64, y: float64) -> float64 {
    edge, other := ellipse, ellipse;
    edge.outline = .FILLED;
    other.outline = .FILLED;
    other.across -= ellipse.thick;
    other.down -= ellipse.thick;
    depth := ellipse_depth(edge, x, y);
    if other.across <= 0 || other.down <= 0 return depth;
    other_depth := ellipse_depth(other, x, y);
    return ifx ellipse.thick >= 0 then min(depth, -other_depth) else min(-depth, other_depth);
}

check_curve_outlines :: () {
    for 1..400 {
        rec := random_rectangle();
        shorter := min(rec.width, rec.height);
        begin_shape("draw_rectangle_lines");
        drawn(draw_rectangle_lines(cast(s32) rec.x, cast(s32) rec.y, cast(s32) rec.width, cast(s32) rec.height, INK));
        whole := Rectangle.{floor(rec.x), floor(rec.y), floor(rec.width), floor(rec.height)};
        expect_area(Rounded.{rec = whole, radius = 0, outline = .THICK, thick = 1}, 0, rounded_depth);
        thick := random_thickness(30);
        begin_shape("draw_rectangle_lines");
        drawn(draw_rectangle_lines(rec, thick, INK));
        rounded := Rounded.{rec = rec, radius = 0, outline = .THICK, thick = thick};
        if thick > 0 expect_area(rounded, 0.02, rounded_depth);
        else expect_area(Rounded.{rec = grown(rec, -thick), radius = 0, outline = .THICK, thick = -thick}, 0.02, rounded_depth);

        roundness := random_between(0.05, 0.9);
        radius := cast(float64) shorter * roundness / 2;
        begin_shape("draw_rectangle_rounded_lines");
        drawn(draw_rectangle_rounded_lines(rec, roundness, 60, INK));
        expect_area(Rounded.{rec = grown(rec, -0.5), radius = radius, outline = .THIN, thick = 0}, 0.4, rounded_depth);
        begin_shape("draw_rectangle_rounded_lines");
        drawn(draw_rectangle_rounded_lines(rec, roundness, 60, thick, INK));
        expect_area(Rounded.{rec = rec, radius = radius, outline = .THICK, thick = thick}, 0.1, rounded_depth);

        ellipse := Ellipse.{center = .{random_between(60, 100), random_between(60, 100)},
                            across = random_between(10, 50), down = random_between(10, 50), outline = .THIN};
        begin_shape("draw_ellipse_lines");
        drawn(draw_ellipse_lines(ellipse.center, xx ellipse.across, xx ellipse.down, INK));
        rasterize();
        for counts if it > 1 fail("drew pixel (%, %) % times", it_index % SIZE, it_index / SIZE, it);
        ellipse.thick = random_thickness(20);
        begin_shape("draw_ellipse_lines");
        drawn(draw_ellipse_lines(ellipse.center, xx ellipse.across, xx ellipse.down, xx ellipse.thick, INK));
        expect_area(ellipse, 0.4, ellipse_outline_depth);
    }
    print("Rectangle, rounded and ellipse outlines\n");
}

grown :: (rec: Rectangle, by: float32) -> Rectangle {
    return .{rec.x - by, rec.y - by, rec.width + 2 * by, rec.height + 2 * by};
}

box :: (left: float32, top: float32, right: float32, bottom: float32) -> Polygon {
    polygon: Polygon;
    polygon.corners.allocator = temp;
    array_add(*polygon.corners, .{left, top}, .{right, top}, .{right, bottom}, .{left, bottom});
    return polygon;
}

expect_nothing :: () {
    rasterize();
    for counts if it fail("drew pixel (%, %) where nothing belongs", it_index % SIZE, it_index / SIZE);
}

check_negative_sizes :: () {
    begin_shape("draw_rectangle_rounded with two negative sides");
    drawn(draw_rectangle_rounded(.{60, 60, -40, -30}, 0, 4, INK));
    expect_area(box(20, 30, 60, 60), 0, polygon_depth);
    begin_shape("draw_rectangle_rounded with one negative side");
    drawn(draw_rectangle_rounded(.{60, 60, -40, 30}, 0, 4, INK));
    expect_nothing();
    begin_shape("draw_rectangle_lines outside an empty rectangle");
    drawn(draw_rectangle_lines(.{60, 60, 0, 30}, -5, INK));
    expect_area(box(55, 55, 65, 95), 0, polygon_depth);
    begin_shape("draw_rectangle_rounded_lines without roundness");
    drawn(draw_rectangle_rounded_lines(.{20.7, 30.7, 50.7, 40.7}, 0, 4, INK));
    expect_area(Rounded.{rec = .{20, 30, 50, 40}, outline = .THICK, thick = 1}, 0, rounded_depth);
    begin_shape("draw_circle_gradient with a negative radius");
    drawn(draw_circle_gradient(.{80, 80}, -40, INK, INK));
    expect_area(Piece.{x = 80, y = 80, outer = 40, end = 360}, 0, piece_depth);
    begin_shape("draw_ellipse with two negative radii");
    drawn(draw_ellipse(Vector2.{80, 80}, -40, -20, INK));
    expect_area(Ellipse.{center = .{80, 80}, across = 40, down = 20}, 0.3, ellipse_depth);
    begin_shape("draw_ellipse with one negative radius");
    drawn(draw_ellipse(Vector2.{80, 80}, -40, 20, INK));
    expect_nothing();
    begin_shape("draw_poly_lines inward from a negative radius");
    drawn(draw_poly_lines(.{80, 80}, 5, -40, 0, 6, INK));
    expect_area(regular_polygon(.{80, 80}, 5, 40, 180), 0.02, polygon_depth);
    begin_shape("draw_poly_lines outward from a negative radius");
    drawn(draw_poly_lines(.{80, 80}, 5, -40, 0, -6, INK));
    expect_nothing();
    print("Negative sizes\n");
}

Stroke :: struct {
    spans: [..] [4] Vector2;
    thick: float64;
    capped: bool;
}

halfway :: (a: Vector2, b: Vector2, amount: float64) -> Vector2 {
    return .{cast(float32) (a.x + (b.x - a.x) * amount), cast(float32) (a.y + (b.y - a.y) * amount)};
}

on_span :: (span: [4] Vector2, amount: float64) -> Vector2 {
    a, b, c := halfway(span[0], span[1], amount), halfway(span[1], span[2], amount), halfway(span[2], span[3], amount);
    return halfway(halfway(a, b, amount), halfway(b, c, amount), amount);
}

stroke_depth :: (stroke: Stroke, x: float64, y: float64) -> float64 {
    SAMPLES :: 60;
    nearest: float64 = FLOAT32_INFINITY;
    beyond_end: float64 = -FLOAT32_INFINITY;
    for span, span_index: stroke.spans {
        before := span[0];
        for 1..SAMPLES {
            after := on_span(span, cast(float64) it / SAMPLES);
            along_x, along_y := cast(float64) after.x - before.x, cast(float64) after.y - before.y;
            length := sqrt(square(along_x) + square(along_y));
            along := ((x - before.x) * along_x + (y - before.y) * along_y) / length;
            inside := clamp(along, 0, length);
            distance := sqrt(square(x - before.x - along_x * inside / length) + square(y - before.y - along_y * inside / length));
            if distance < nearest {
                nearest = distance;
                first := span_index == 0 && it == 1;
                last := span_index == stroke.spans.count - 1 && it == SAMPLES;
                beyond_end = -FLOAT32_INFINITY;
                if first beyond_end = -along;
                if last  beyond_end = max(beyond_end, along - length);
            }
            before = after;
        }
    }
    depth := stroke.thick / 2 - nearest;
    return ifx stroke.capped then depth else min(depth, -beyond_end);
}

stroke_of :: (thick: float64, capped: bool, spans: .. [4] Vector2) -> Stroke {
    stroke := Stroke.{thick = thick, capped = capped};
    stroke.spans.allocator = temp;
    for spans array_add(*stroke.spans, it);
    return stroke;
}

basis_span :: (a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> [4] Vector2 {
    THIRD :: 1.0 / 3;
    first, second := halfway(b, c, THIRD), halfway(b, c, 2 * THIRD);
    return .[halfway(halfway(a, b, 2 * THIRD), first, 0.5), first, second, halfway(second, halfway(c, d, THIRD), 0.5)];
}

catmull_rom_span :: (a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> [4] Vector2 {
    return .[b, b + (c - a) * (1.0 / 6), c - (d - b) * (1.0 / 6), c];
}

quadratic_span :: (a: Vector2, b: Vector2, c: Vector2) -> [4] Vector2 {
    THIRD :: 1.0 / 3;
    return .[a, halfway(a, b, 2 * THIRD), halfway(b, c, THIRD), c];
}

check_curved_strokes :: () {
    CURVE_MARGIN :: 0.7;
    for 1..12 {
        reset_temporary_storage();
        points: [7] Vector2;
        for * points {
            it.* = .{xx (14 + 22 * it_index + random_between(-2, 2)), xx (80 + random_between(-14, 14))};
        }
        a, b, c, d := points[0], points[2], points[4], points[6];
        thick := random_between(2, 12);

        begin_shape("draw_spline_segment_bezier_cubic");
        drawn(draw_spline_segment_bezier_cubic(a, b, c, d, thick, INK));
        expect_area(stroke_of(thick, false, .[a, b, c, d]), CURVE_MARGIN, stroke_depth);
        begin_shape("draw_spline_bezier_cubic");
        drawn(draw_spline_bezier_cubic(.[a, b, c, d, a, b], thick, INK));
        expect_area(stroke_of(thick, false, .[a, b, c, d]), CURVE_MARGIN, stroke_depth);
        begin_shape("draw_spline_segment_bezier_quadratic");
        drawn(draw_spline_segment_bezier_quadratic(a, b, d, thick, INK));
        expect_area(stroke_of(thick, false, quadratic_span(a, b, d)), CURVE_MARGIN, stroke_depth);

        smooth := halfway(b, c, 0.5);
        begin_shape("draw_spline_bezier_quadratic");
        drawn(draw_spline_bezier_quadratic(.[a, b, smooth, c, d], thick, INK));
        expect_area(stroke_of(thick, false, quadratic_span(a, b, smooth), quadratic_span(smooth, c, d)), CURVE_MARGIN, stroke_depth);

        begin_shape("draw_spline_segment_basis");
        drawn(draw_spline_segment_basis(a, b, c, d, thick, INK));
        expect_area(stroke_of(thick, false, basis_span(a, b, c, d)), CURVE_MARGIN, stroke_depth);
        begin_shape("draw_spline_segment_catmull_rom");
        drawn(draw_spline_segment_catmull_rom(a, b, c, d, thick, INK));
        expect_area(stroke_of(thick, false, catmull_rom_span(a, b, c, d)), CURVE_MARGIN, stroke_depth);

        whole := stroke_of(thick, true);
        for 0..3 array_add(*whole.spans, basis_span(points[it], points[it + 1], points[it + 2], points[it + 3]));
        begin_shape("draw_spline_basis");
        drawn(draw_spline_basis(points, thick, INK));
        expect_area(whole, CURVE_MARGIN, stroke_depth);

        thin := min(thick, 5);
        whole = stroke_of(thin, true);
        for 0..3 array_add(*whole.spans, catmull_rom_span(points[it], points[it + 1], points[it + 2], points[it + 3]));
        begin_shape("draw_spline_catmull_rom");
        drawn(draw_spline_catmull_rom(points, thin, INK));
        expect_area(whole, CURVE_MARGIN, stroke_depth);
    }
    print("Curved strokes\n");
}

Boxes :: struct {
    boxes: [] Polygon;
}

boxes_depth :: (union_of: Boxes, x: float64, y: float64) -> float64 {
    depth: float64 = -FLOAT32_INFINITY;
    for union_of.boxes depth = max(depth, polygon_depth(it, x, y));
    return depth;
}

segment_box :: (from: Vector2, to: Vector2, thick: float32) -> Polygon {
    along := to - from;
    across := Vector2.{-along.y, along.x} * (thick / (2 * length(along)));
    polygon: Polygon;
    polygon.corners.allocator = temp;
    array_add(*polygon.corners, from - across, to - across, to + across, from + across);
    return polygon;
}

expect_kept_width :: (boxes: [] Polygon) {
    rasterize();
    for row: 0..SIZE-1 for column: 0..SIZE-1 {
        depth := boxes_depth(.{boxes}, column + 0.5, row + 0.5);
        count := counts[row * SIZE + column];
        if depth > 0.01 && !count fail("left out pixel (%, %), % inside", column, row, depth);
        if depth < -0.01 && count fail("drew pixel (%, %), % outside", column, row, -depth);
    }
}

check_straight_strokes :: () {
    begin_shape("draw_spline_linear around a corner");
    drawn(draw_spline_linear(.[.{20, 20}, .{100, 20}, .{100, 20}, .{100, 90}], 10, INK));
    expect_area(Boxes.{.[box(20, 15, 105, 25), box(95, 15, 105, 90)]}, 0, boxes_depth);
    for back: Vector2.[.{25, 25}, .{25, 25.001}, .{25, 28}] {
        begin_shape(tprint("draw_spline_linear back to %", back));
        drawn(draw_spline_linear(.[.{15, 25}, .{80, 25}, back], 8, INK));
        expect_kept_width(.[box(15, 21, 80, 29), segment_box(.{80, 25}, back, 8)]);
    }
    begin_shape("draw_spline_segment_linear");
    drawn(draw_spline_segment_linear(.{20, 40}, .{90, 40}, 6, INK));
    expect_area(box(20, 37, 90, 43), 0, polygon_depth);
    begin_shape("draw_line_bezier between two points of one height");
    drawn(draw_line_bezier(.{20, 40}, .{90, 40}, 6, INK));
    expect_area(box(20, 37, 90, 43), 0, polygon_depth);
    begin_shape("draw_spline_linear without width");
    drawn(draw_spline_linear(.[.{20, 20}, .{100, 20}], -3, INK));
    expect_nothing();

    begin_shape("draw_line_strip");
    drawn(draw_line_strip(.[.{10, 10}, .{50, 10}, .{50, 40}], INK));
    expect_area(Boxes.{.[box(10, 10, 51, 11), box(50, 10, 51, 40)]}, 0, boxes_depth);

    begin_shape("draw_line_dashed");
    drawn(draw_line_dashed(.{10, 20}, .{52, 20}, 10, 5, INK));
    expect_area(Boxes.{.[box(10, 20, 20, 21), box(25, 20, 35, 21), box(40, 20, 50, 21)]}, 0, boxes_depth);
    begin_shape("draw_line_dashed upwards");
    drawn(draw_line_dashed(.{30, 90}, .{30, 62}, 10, 5, INK));
    expect_area(Boxes.{.[box(30, 80, 31, 90), box(30, 65, 31, 75)]}, 0, boxes_depth);
    begin_shape("draw_line_dashed shorter than a dash and a space");
    drawn(draw_line_dashed(.{10, 20}, .{24, 20}, 10, 5, INK));
    expect_area(box(10, 20, 24, 21), 0, polygon_depth);
    begin_shape("draw_line_dashed without spaces");
    drawn(draw_line_dashed(.{10, 20}, .{90, 20}, 4, -4, INK));
    expect_area(box(10, 20, 90, 21), 0, polygon_depth);
    begin_shape("draw_line_dashed from far outside the frame");
    drawn(draw_line_dashed(.{-1000, 20}, .{60, 20}, 10, 5, INK));
    expect_area(Boxes.{.[box(5, 20, 15, 21), box(20, 20, 30, 21), box(35, 20, 45, 21), box(50, 20, 60, 21)]}, 0, boxes_depth);
    begin_shape("draw_line_dashed with more dashes than numbers can count");
    drawn(draw_line_dashed(.{-1.0e17, 20}, .{1.0e17, 20}, 1, 1, INK));
    print("Straight strokes, strips and dashes\n");
}

begin_zoomed :: (name: string, zoom: float32) {
    begin_shape(name);
    drawn(begin_mode_2d(.{offset = .{80, 80}, target = .{10, 10}, zoom = zoom}));
}

check_camera :: () {
    begin_zoomed("a ring outline through a camera", 2);
    drawn(draw_ring_lines(.{10, 10}, 10, 30, 0, 270, 90, 4, INK));
    expect_area(Piece.{x = 80, y = 80, inner = 20, outer = 60, end = 270, outline = .THICK, thick = 8}, 0.6, piece_depth);
    begin_zoomed("a one-pixel outline through a camera", 2);
    drawn(draw_rectangle_lines(0, 0, 20, 30, INK));
    expect_area(Rounded.{rec = .{60, 60, 40, 60}, outline = .THICK, thick = 1}, 0, rounded_depth);
    begin_zoomed("a spline through a camera", 2);
    drawn(draw_spline_linear(.[.{0, 10}, .{20, 10}], 5, INK));
    expect_area(box(60, 75, 100, 85), 0, polygon_depth);

    for zoom: float32.[0, xx 1.0e-42, xx 1.0e38] {
        begin_zoomed(tprint("a camera with zoom %", zoom), zoom);
        drawn(draw_rectangle_lines(0, 0, 20, 30, INK));
        drawn(draw_rectangle_lines(Rectangle.{0, 0, 20, 30}, 3, INK));
        drawn(draw_triangle_lines(.{0, 0}, .{0, 9}, .{9, 9}, INK));
        drawn(draw_line_dashed(.{0, 0}, .{1.0e30, 9}, 2, 2, INK));
        drawn(draw_circle_sector(.{0, 0}, 9, 0, 90, 0, INK));
        drawn(draw_circle_gradient(.{0, 0}, 9, INK, INK));
        drawn(draw_spline_catmull_rom(.[.{0, 0}, .{0, 9}, .{9, 9}, .{9, 0}], 3, INK));
        if zoom < 1 expect_nothing();
    }
    print("Camera\n");
}

rejected :: (call: Code, expected: string) #expand {
    ok, error := #insert call;
    if ok || error != expected fail("gave the result % and the error '%', expected '%'", ok, error, expected);
    expect_nothing();
}

check_errors :: () {
    NUMBERS :: "The positions, sizes, angles and widths of a shape must be finite.";
    POINTS :: "The points of a shape must be finite.";
    SEGMENTS :: "A shape can have at most 65536 segments or sides.";
    here, there, nowhere := Vector2.{20, 20}, Vector2.{90, 70}, Vector2.{FLOAT32_INFINITY, 20};
    begin_shape("a call with impossible numbers");
    rejected(draw_ellipse(nowhere, 20, 20, INK), NUMBERS);
    rejected(draw_ring(here, 5, FLOAT32_NAN, 0, 90, 0, INK), NUMBERS);
    rejected(draw_line_bezier(here, there, FLOAT32_INFINITY, INK), NUMBERS);
    rejected(draw_line_strip(.[here, nowhere], INK), POINTS);
    rejected(draw_poly(here, 65537, 10, 0, INK), SEGMENTS);
    rejected(draw_poly(here, 1 << 32, 10, 0, INK), SEGMENTS);
    rejected(draw_circle_sector(here, 10, 0, 90, 65537, INK), SEGMENTS);
    begin_shape("a call with too few points");
    rejected(draw_line_strip(.[here], INK), "draw_line_strip() needs at least 2 points.");
    rejected(draw_triangle_fan(.[here, there], INK), "draw_triangle_fan() needs at least 3 points.");
    rejected(draw_spline_basis(.[here, there, here], 3, INK), "draw_spline_basis() needs at least 4 points.");
    rejected(draw_spline_bezier_quadratic(.[here, there], 3, INK), "draw_spline_bezier_quadratic() needs at least 3 points.");
    begin_shape("a call outside a frame");
    state.frame.stage = .PREPARING;
    rejected(draw_poly(here, 5, 10, 0, INK), "Call begin_drawing() before draw_poly().");
    print("Errors\n");
}

expect_color :: (column: s64, row: s64, expected: [4] float64) {
    index := row * SIZE + column;
    if counts[index] != 1 fail("drew pixel (%, %) % times", column, row, counts[index]);
    for expected if abs(colors[index][it_index] - it) > 1.01 {
        fail("pixel (%, %) has color %, expected %", column, row, colors[index], expected);
    }
}

mixed :: (from: Color, to: Color, amount: float64) -> [4] float64 {
    mix :: (a: u8, b: u8) -> float64 #expand { return a + (cast(float64) b - a) * amount; }
    return .[mix(from.r, to.r), mix(from.g, to.g), mix(from.b, to.b), mix(from.a, to.a)];
}

check_gradients :: () {
    begin_shape("draw_rectangle_gradient_v");
    drawn(draw_rectangle_gradient_v(10, 20, 100, 80, RED, BLUE));
    rasterize();
    for row: 20..99 for column: s64.[10, 60, 109] expect_color(column, row, mixed(RED, BLUE, (row + 0.5 - 20) / 80));

    begin_shape("draw_rectangle_gradient_h");
    drawn(draw_rectangle_gradient_h(10, 20, 100, 80, RED, BLUE));
    rasterize();
    for column: 10..109 for row: s64.[20, 60, 99] expect_color(column, row, mixed(RED, BLUE, (column + 0.5 - 10) / 100));

    begin_shape("draw_rectangle_gradient");
    drawn(draw_rectangle_gradient(.{0, 0, 160, 160}, RED, GREEN, BLUE, BLANK));
    rasterize();
    for row: 0..159 {
        expect_color(0, row, mixed(RED, GREEN, (row + 0.5) / 160));
        expect_color(159, row, mixed(BLANK, BLUE, (row + 0.5) / 160));
    }

    begin_shape("draw_triangle_gradient");
    drawn(draw_triangle_gradient(.{0, 0}, .{0, 160}, .{160, 160}, RED, GREEN, BLUE));
    rasterize();
    for row: 1..159 expect_color(0, row, mixed(RED, GREEN, (row + 0.5) / 160));
    for column: 0..158 expect_color(column, 159, mixed(GREEN, BLUE, (column + 0.5) / 160));

    begin_shape("draw_circle_gradient");
    drawn(draw_circle_gradient(.{80, 80}, 70, WHITE, BLANK));
    rasterize();
    for row: 0..SIZE-1 for column: 0..SIZE-1 {
        distance := sqrt(square(column + 0.5 - 80) + square(row + 0.5 - 80));
        if distance < 70 expect_color(column, row, mixed(WHITE, BLANK, distance / 70));
        else if counts[row * SIZE + column] fail("drew pixel (%, %) outside the circle", column, row);
    }
    print("Gradients\n");
}

main :: () {
    random_seed(105);
    check_filled_pieces();
    check_filled_polygons();
    check_filled_curves();
    check_gradients();
    check_piece_outlines();
    check_polygon_outlines();
    check_curve_outlines();
    check_negative_sizes();
    check_straight_strokes();
    check_curved_strokes();
    check_camera();
    check_errors();
    print("PASS shape coverage\n");
}
