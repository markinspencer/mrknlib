image_clear_background :: (dst: *Image, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    fill(canvas, 0, 0, cast(float64) canvas.width, cast(float64) canvas.height);
    return true, "";
}

image_draw_pixel :: (dst: *Image, x: int, y: int, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    fill_pixel(canvas, .{cast(float64) x, cast(float64) y});
    return true, "";
}

image_draw_pixel :: (dst: *Image, position: Vector2, color: Color) -> bool, error: string {
    if !all_finite(position) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    fill_pixel(canvas, whole(position));
    return true, "";
}

image_draw_line :: (dst: *Image, start_x: int, start_y: int, end_x: int, end_y: int, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    stroke(canvas, .{cast(float64) start_x, cast(float64) start_y}, .{cast(float64) end_x, cast(float64) end_y});
    return true, "";
}

image_draw_line :: (dst: *Image, start: Vector2, end: Vector2, color: Color) -> bool, error: string {
    return image_draw_line(dst, start, end, 1, color);
}

image_draw_line :: (dst: *Image, start: Vector2, end: Vector2, thick: int, color: Color) -> bool, error: string {
    if !all_finite(start, end) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    stroke(canvas, nearest(start), nearest(end), thick);
    return true, "";
}

image_draw_line_strip :: (dst: *Image, points: [] Vector2, color: Color) -> bool, error: string {
    if !all_finite(..points) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    for 1..points.count-1 stroke(canvas, nearest(points[it - 1]), nearest(points[it]));
    return true, "";
}

image_draw_triangle :: (dst: *Image, v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, error: string {
    return image_draw_triangle_fan(dst, Vector2.[v1, v2, v3], color);
}

image_draw_triangle_gradient :: (dst: *Image, v1: Vector2, v2: Vector2, v3: Vector2, c1: Color, c2: Color, c3: Color) -> bool, error: string {
    if !all_finite(v1, v2, v3) return false, NOT_FINITE;
    canvas, error := open_canvas(dst);
    if error return false, error;
    triangle := Corner.[corner(v1, c1), corner(v2, c2), corner(v3, c3)];
    first, end := triangle_rows(triangle, canvas.height);
    for y: first..end-1 {
        left, right := triangle_row(triangle, cast(float64) y);
        blend := Row_Blend.{left.x, right.x - left.x, left.color, right.color};
        shade(canvas, y, Math.ceil(left.x), Math.floor(right.x) + 1, blend);
    }
    return true, "";
}

image_draw_triangle_lines :: (dst: *Image, v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, error: string {
    if !all_finite(v1, v2, v3) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    stroke(canvas, whole(v1), whole(v2));
    stroke(canvas, whole(v2), whole(v3));
    stroke(canvas, whole(v3), whole(v1));
    return true, "";
}

image_draw_triangle_fan :: (dst: *Image, points: [] Vector2, color: Color) -> bool, error: string {
    if !all_finite(..points) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    for 2..points.count-1 fill_triangle(canvas, points[0], points[it - 1], points[it]);
    return true, "";
}

image_draw_triangle_strip :: (dst: *Image, points: [] Vector2, color: Color) -> bool, error: string {
    if !all_finite(..points) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    for 2..points.count-1 fill_triangle(canvas, points[it - 2], points[it - 1], points[it]);
    return true, "";
}

image_draw_rectangle :: (dst: *Image, x: int, y: int, width: int, height: int, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    left, top := cast(float64) x, cast(float64) y;
    fill(canvas, left, top, left + width, top + height);
    return true, "";
}

image_draw_rectangle :: (dst: *Image, position: Vector2, size: Vector2, color: Color) -> bool, error: string {
    return image_draw_rectangle(dst, .{position.x, position.y, size.x, size.y}, color);
}

image_draw_rectangle :: (dst: *Image, rec: Rectangle, color: Color) -> bool, error: string {
    if !all_finite(rec) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    left, right := whole_range(rec.x, rec.width);
    top, bottom := whole_range(rec.y, rec.height);
    fill(canvas, left, top, right, bottom);
    return true, "";
}

image_draw_rectangle :: (dst: *Image, rec: Rectangle, origin: Vector2, rotation: float32, color: Color) -> bool, error: string {
    if !all_finite(rec) || !all_finite(origin) || !Math.is_finite(rotation) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    placement := Placement.{origin = exact(origin), width = rec.width, height = rec.height};
    placement.pivot = .{cast(float64) rec.x + origin.x, cast(float64) rec.y + origin.y};
    placement.cosine, placement.sine = turn(rotation);
    first, end := placement_rows(placement, canvas.height);
    for y: first..end-1 {
        left, right := placement_row(placement, y, canvas.width);
        fill(canvas, cast(float64) left, cast(float64) y, cast(float64) right, cast(float64) y + 1);
    }
    return true, "";
}

image_draw_rectangle_lines :: (dst: *Image, x: int, y: int, width: int, height: int, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    left, top := cast(float64) x, cast(float64) y;
    frame(canvas, left, top, left + width, top + height, 1);
    return true, "";
}

image_draw_rectangle_lines :: (dst: *Image, rec: Rectangle, thick: int, color: Color) -> bool, error: string {
    if !all_finite(rec) return false, NOT_FINITE;
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    left, right := whole_range(rec.x, rec.width);
    top, bottom := whole_range(rec.y, rec.height);
    frame(canvas, left, top, right, bottom, thick);
    return true, "";
}

image_draw_rectangle_gradient :: (dst: *Image, rec: Rectangle, top_left: Color, bottom_left: Color,
                                  bottom_right: Color, top_right: Color) -> bool, error: string {
    if !all_finite(rec) return false, NOT_FINITE;
    canvas, error := open_canvas(dst);
    if error return false, error;
    if rec.width <= 0 || rec.height <= 0 return true, "";
    left_edge := Row_Blend.{rec.y, rec.height, color_normalize(top_left), color_normalize(bottom_left)};
    right_edge := Row_Blend.{rec.y, rec.height, color_normalize(top_right), color_normalize(bottom_right)};
    left, right := outer_range(rec.x, rec.width);
    top, bottom := outer_range(rec.y, rec.height);
    first, end := visible(top, bottom, canvas.height);
    for y: first..end-1 {
        blend := Row_Blend.{rec.x, rec.width, color_at(left_edge, y), color_at(right_edge, y)};
        shade(canvas, y, left, right, blend);
    }
    return true, "";
}

image_draw_circle :: (dst: *Image, center_x: int, center_y: int, radius: int, color: Color) -> bool, error: string {
    return fill_circle(dst, point_at(center_x, center_y), radius, color);
}

image_draw_circle :: (dst: *Image, center: Vector2, radius: int, color: Color) -> bool, error: string {
    if !all_finite(center) return false, NOT_FINITE;
    return fill_circle(dst, whole(center), radius, color);
}

image_draw_circle_lines :: (dst: *Image, center_x: int, center_y: int, radius: int, color: Color) -> bool, error: string {
    return outline_circle(dst, point_at(center_x, center_y), radius, color);
}

image_draw_circle_lines :: (dst: *Image, center: Vector2, radius: int, color: Color) -> bool, error: string {
    if !all_finite(center) return false, NOT_FINITE;
    return outline_circle(dst, whole(center), radius, color);
}

image_draw_circle_gradient :: (dst: *Image, center: Vector2, radius: float32, inner: Color, outer: Color) -> bool, error: string {
    if !all_finite(center) || !Math.is_finite(radius) return false, NOT_FINITE;
    canvas, error := open_canvas(dst);
    if error return false, error;
    if radius <= 0 return true, "";
    middle := exact(center);
    blend := Radial_Blend.{center = middle, radius = radius, inner = color_normalize(inner), outer = color_normalize(outer)};
    first, end := visible(Math.floor(middle.y - radius), Math.ceil(middle.y + radius), canvas.height);
    for y: first..end-1 {
        blend.y = cast(float64) y;
        left, right := visible(Math.floor(middle.x - radius), Math.ceil(middle.x + radius), canvas.width);
        while left < right && distance(blend, left) > radius left += 1;
        while left < right && distance(blend, right - 1) > radius right -= 1;
        shade(canvas, y, cast(float64) left, cast(float64) right, blend);
    }
    return true, "";
}

image_draw_image :: (dst: *Image, src: Image, x: int, y: int, tint: Color = WHITE) -> bool, error: string {
    placement := Placement.{pivot = .{cast(float64) x, cast(float64) y}, width = src.width, height = src.height};
    return composite(dst, src, .{0, 0, src.width, src.height}, placement, tint);
}

image_draw_image :: (dst: *Image, src: Image, position: Vector2, rotation: float32, scale: float32, tint: Color = WHITE) -> bool, error: string {
    if !all_finite(position) || !Math.is_finite(rotation) || !Math.is_finite(scale) return false, NOT_FINITE;
    size := Math.abs(cast(float64) scale);
    placement := Placement.{pivot = exact(position), width = src.width * size, height = src.height * size};
    placement.cosine, placement.sine = turn(rotation);
    if scale < 0 {
        placement.cosine = -placement.cosine;
        placement.sine = -placement.sine;
    }
    return composite(dst, src, .{0, 0, src.width, src.height}, placement, tint);
}

image_draw_image :: (dst: *Image, src: Image, src_rec: Rectangle, position: Vector2, tint: Color = WHITE) -> bool, error: string {
    return image_draw_image(dst, src, src_rec, .{position.x, position.y, src_rec.width, src_rec.height}, .{}, 0, tint);
}

image_draw_image :: (dst: *Image, src: Image, src_rec: Rectangle, dst_rec: Rectangle, origin: Vector2, rotation: float32,
                     tint: Color = WHITE) -> bool, error: string {
    if !all_finite(src_rec) || !all_finite(dst_rec) || !all_finite(origin) || !Math.is_finite(rotation) {
        return false, NOT_FINITE;
    }
    if src_rec.width < 0 || src_rec.height < 0 || dst_rec.width < 0 || dst_rec.height < 0 {
        return false, "The source and destination of an image need a width and height of zero or more.";
    }
    first_column, end_column := whole_range(src_rec.x, src_rec.width);
    first_row, end_row := whole_range(src_rec.y, src_rec.height);
    cells: Cells;
    cells.left, cells.right = visible(first_column, end_column, src.width);
    cells.top, cells.bottom = visible(first_row, end_row, src.height);
    corner := Point.{whole(dst_rec.x), whole(dst_rec.y)};
    placement := Placement.{pivot = corner, width = whole(dst_rec.width), height = whole(dst_rec.height)};
    placement.cosine, placement.sine = turn(rotation);
    is_upright := placement.cosine == 1;
    if is_upright && needs_resize(cells, placement) return composite_smoothly(dst, src, cells, placement, tint);
    if !is_upright {
        placement.pivot = .{corner.x + origin.x, corner.y + origin.y};
        placement.origin = exact(origin);
    }
    return composite(dst, src, cells, placement, tint);
}

image_draw_text :: (dst: *Image, text: string, x: int, y: int, font_size: int, color: Color) -> bool, error: string {
    size, spacing := default_text_size(font_size);
    return image_draw_text(dst, get_font_default(), text, .{xx x, xx y}, size, spacing, color);
}

image_draw_text :: (dst: *Image, font: Font, text: string, position: Vector2, font_size: float32, spacing: float32,
                    tint: Color = WHITE) -> bool, error: string {
    return image_draw_text(dst, font, text, position, .{}, 0, font_size, spacing, tint);
}

image_draw_text :: (dst: *Image, font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32,
                    font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, error: string {
    if !all_finite(position, origin) || !Math.is_finite(rotation) return false, NOT_FINITE;
    loaded, error := find_text_font(font, font_size, spacing);
    if error return false, error;
    _, error = open_canvas(dst);
    if error return false, error;

    placement: Placement;
    placement.cosine, placement.sine = turn(rotation);
    layout := text_layout(loaded, font_size, spacing);
    place := place_text(position.x - origin.x * placement.cosine + origin.y * placement.sine,
                        position.y - origin.x * placement.sine - origin.y * placement.cosine,
                        placement.cosine, placement.sine, true, layout.scale);
    remaining := text;
    while true {
        placed, found := next_glyph(*layout, *remaining);
        if !found return true, "";
        placement.pivot.x, placement.pivot.y = corner_on(place, placed.left, placed.top);
        placement.width, placement.height = placed.right - placed.left, placed.bottom - placed.top;
        error = paint_glyph(dst, loaded.font.glyphs[placed.number], placement, tint);
        if error return false, error;
    }
    return true, "";
}

#scope_file

#import "Basic";
Math :: #import "Math";

SPAN :: 256;
LARGEST_PIXEL :: 16;
LINE_STEPS :: 65536.0;
LONGEST_STEPPED_LINE :: 32767;
QUARTER_TURN_TOLERANCE :: 0.000001;
NOT_FINITE :: "Positions, sizes and angles must be finite numbers.";
COMPRESSED :: "Compressed pixels cannot be drawn on or used as a source. Call image_decompress() first.";

Point :: struct {
    x, y: float64;
}

Canvas :: struct {
    width, height: s64;
    format: PixelFormat;
    pixel_size: s64;
    pixels: [] u8;
    ink: [LARGEST_PIXEL] u8;
}

Corner :: struct {
    x, y: float64;
    color: Vector4;
}

Row_Blend :: struct {
    start, length: float64;
    first, last: Vector4;
}

Radial_Blend :: struct {
    center: Point;
    radius: float64;
    y: float64;
    inner, outer: Vector4;
}

Circle_Arc :: struct {
    side: float64 = -1;
    run_first: float64;
    run_last: float64 = -1;
}

Placement :: struct {
    pivot, origin: Point;
    width, height: float64;
    cosine: float64 = 1;
    sine: float64;
}

Cells :: struct {
    left, top, right, bottom: s64;
}

all_finite :: (points: ..Vector2) -> bool {
    for points if !Math.is_finite(it.x) || !Math.is_finite(it.y) return false;
    return true;
}

all_finite :: (rectangle: Rectangle) -> bool {
    return all_finite(.{rectangle.x, rectangle.y}, .{rectangle.width, rectangle.height});
}

exact :: (v: Vector2) -> Point {
    return .{v.x, v.y};
}

whole :: (value: float64) -> float64 {
    return ifx value < 0 then Math.ceil(value) else Math.floor(value);
}

point_at :: (x: s64, y: s64) -> Point {
    return .{cast(float64) x, cast(float64) y};
}

whole :: (v: Vector2) -> Point {
    return .{whole(v.x), whole(v.y)};
}

nearest :: (v: Vector2) -> Point {
    return .{Math.floor(v.x + 0.5), Math.floor(v.y + 0.5)};
}

whole_range :: (start: float32, size: float32) -> first: float64, end: float64 {
    first := whole(start);
    if start < 0 return first, whole(start + size);
    return first, first + whole(size);
}

outer_range :: (start: float32, size: float32) -> first: float64, end: float64 {
    return Math.floor(cast(float64) start), Math.ceil(cast(float64) (start + size));
}

visible :: (first: float64, end: float64, limit: s64) -> first: s64, end: s64 {
    edge := cast(float64) limit;
    if first >= end || first >= edge || end <= 0 return 0, 0;
    return cast,trunc(s64) max(first, 0.0), cast,trunc(s64) min(end, edge);
}

first_level :: (image: Image) -> Image, error: string {
    valid, error := is_image_valid(image);
    if !valid return .{}, error;
    if !bytes_per_pixel(image.format) return .{}, COMPRESSED;
    level := image_level(image, 0);
    return level, "";
}

open_canvas :: (image: *Image, color: Color = BLANK) -> Canvas, error: string {
    level, error := first_level(image.*);
    if error return .{}, error;
    image.mipmaps = 1;
    image.data = level.data;
    canvas := Canvas.{width = level.width, height = level.height, format = level.format,
                      pixel_size = bytes_per_pixel(level.format), pixels = level.data};
    set_pixel_color(canvas.ink, color, canvas.format);
    return canvas, "";
}

pixel_run :: (canvas: Canvas, x: s64, y: s64, count: s64) -> [] u8 {
    return array_view(canvas.pixels, (y * canvas.width + x) * canvas.pixel_size, count * canvas.pixel_size);
}

fill :: (canvas: Canvas, left: float64, top: float64, right: float64, bottom: float64) {
    first, end := visible(left, right, canvas.width);
    first_row, end_row := visible(top, bottom, canvas.height);
    if first == end || first_row == end_row return;

    row := pixel_run(canvas, first, first_row, end - first);
    memcpy(row.data, canvas.ink.data, canvas.pixel_size);
    filled := canvas.pixel_size;
    while filled < row.count {
        count := min(filled, row.count - filled);
        memcpy(row.data + filled, row.data, count);
        filled += count;
    }
    for y: first_row+1..end_row-1 memcpy(pixel_run(canvas, first, y, end - first).data, row.data, row.count);
}

fill_pixel :: (canvas: Canvas, pixel: Point) {
    fill(canvas, pixel.x, pixel.y, pixel.x + 1, pixel.y + 1);
}

fill_run :: (canvas: Canvas, y: s64, first: float64, last: float64) {
    fill(canvas, first, cast(float64) y, last + 1, cast(float64) y + 1);
}

frame :: (canvas: Canvas, left: float64, top: float64, right: float64, bottom: float64, thickness: s64) {
    fill(canvas, left, top, right, min(top + thickness, bottom));
    fill(canvas, left, max(bottom - thickness, top), right, bottom);
    fill(canvas, left, top, min(left + thickness, right), bottom);
    fill(canvas, max(right - thickness, left), top, right, bottom);
}

fill_circle :: (dst: *Image, middle: Point, radius: s64, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    if radius < 0 return true, "";
    first, end := visible(middle.y - radius, middle.y + radius + 1, canvas.height);
    for y: first..end-1 {
        arc := circle_arc(cast(float64) radius, Math.abs(y - middle.y));
        reach := max(arc.side, arc.run_last);
        fill_run(canvas, y, middle.x - reach, middle.x + reach);
    }
    return true, "";
}

outline_circle :: (dst: *Image, middle: Point, radius: s64, color: Color) -> bool, error: string {
    canvas, error := open_canvas(dst, color);
    if error return false, error;
    if radius < 0 return true, "";
    first, end := visible(middle.y - radius, middle.y + radius + 1, canvas.height);
    for y: first..end-1 {
        arc := circle_arc(cast(float64) radius, Math.abs(y - middle.y));
        if arc.side >= 0 {
            fill_run(canvas, y, middle.x - arc.side, middle.x - arc.side);
            fill_run(canvas, y, middle.x + arc.side, middle.x + arc.side);
        }
        fill_run(canvas, y, middle.x - arc.run_last, middle.x - arc.run_first);
        fill_run(canvas, y, middle.x + arc.run_first, middle.x + arc.run_last);
    }
    return true, "";
}

shade :: (canvas: Canvas, y: s64, left: float64, right: float64, blend: $Blend) {
    values: [SPAN] Vector4 = ---;
    first, end := visible(left, right, canvas.width);
    while first < end {
        count := min(SPAN, end - first);
        for 0..count-1 values[it] = color_at(blend, first + it);
        write_pixels(pixel_run(canvas, first, y, count), canvas.format, array_view(values, 0, count));
        first += count;
    }
}

mix :: (start: Vector4, end: Vector4, amount: float64) -> Vector4 {
    return start * cast(float32) (1 - amount) + end * cast(float32) amount;
}

color_at :: (blend: Row_Blend, position: s64) -> Vector4 {
    if blend.length <= 0 return blend.first;
    amount := (position - blend.start) / blend.length;
    return mix(blend.first, blend.last, min(max(amount, 0.0), 1.0));
}

color_at :: (blend: Radial_Blend, x: s64) -> Vector4 {
    return mix(blend.inner, blend.outer, distance(blend, x) / blend.radius);
}

distance :: (blend: Radial_Blend, x: s64) -> float64 {
    across := cast(float64) x + 0.5 - blend.center.x;
    down := cast(float64) blend.y + 0.5 - blend.center.y;
    return Math.sqrt(across * across + down * down);
}

stroke :: (canvas: Canvas, start: Point, end: Point, thickness: s64 = 1) {
    before := whole((cast(float64) thickness - 1) / 2);
    across := end.x - start.x;
    down := end.y - start.y;
    if Math.abs(down) >= Math.abs(across) {
        slope := line_slope(across, Math.abs(down));
        first, last := visible(min(start.y, end.y), max(start.y, end.y) + 1, canvas.height);
        for y: first..last-1 {
            left := start.x + Math.floor(0.5 + Math.abs(y - start.y) * slope) - before;
            fill(canvas, left, cast(float64) y, left + thickness, cast(float64) y + 1);
        }
    } else {
        slope := line_slope(down, Math.abs(across));
        first, last := visible(min(start.x, end.x), max(start.x, end.x) + 1, canvas.width);
        for x: first..last-1 {
            top := start.y + Math.floor(0.5 + Math.abs(x - start.x) * slope) - before;
            fill(canvas, cast(float64) x, top, cast(float64) x + 1, top + thickness);
        }
    }
}

line_slope :: (short: float64, long: float64) -> float64 {
    if long == 0 return 0;
    slope := short / long;
    return ifx long <= LONGEST_STEPPED_LINE then whole(slope * LINE_STEPS) / LINE_STEPS else slope;
}

corner :: (position: Vector2, color: Color) -> Corner {
    return .{position.x, position.y, color_normalize(color)};
}

fill_triangle :: (canvas: Canvas, a: Vector2, b: Vector2, c: Vector2) {
    triangle := Corner.[corner(a, BLANK), corner(b, BLANK), corner(c, BLANK)];
    first, end := triangle_rows(triangle, canvas.height);
    for y: first..end-1 {
        left, right := triangle_row(triangle, cast(float64) y);
        fill_run(canvas, y, Math.ceil(left.x), Math.floor(right.x));
    }
}

triangle_rows :: (triangle: [3] Corner, limit: s64) -> first: s64, end: s64 {
    top := min(triangle[0].y, triangle[1].y, triangle[2].y);
    bottom := max(triangle[0].y, triangle[1].y, triangle[2].y);
    first, end := visible(Math.ceil(top), Math.floor(bottom) + 1, limit);
    return first, end;
}

triangle_row :: (triangle: [3] Corner, y: float64) -> left: Corner, right: Corner {
    left := Corner.{x = Math.FLOAT64_INFINITY};
    right := Corner.{x = -Math.FLOAT64_INFINITY};
    for triangle {
        next := triangle[(it_index + 1) % 3];
        upper := ifx it.y <= next.y then it else next;
        lower := ifx it.y <= next.y then next else it;
        if y < upper.y || y > lower.y continue;
        for point: Corner.[edge_point(upper, lower, y), edge_point(lower, upper, y)] {
            if point.x < left.x left = point;
            if point.x > right.x right = point;
        }
    }
    return left, right;
}

edge_point :: (near: Corner, far: Corner, y: float64) -> Corner {
    if y == near.y return near;
    if y == far.y return far;
    height := far.y - near.y;
    return .{near.x + (y - near.y) * (far.x - near.x) / height, y, mix(near.color, far.color, (y - near.y) / height)};
}

circle_arc :: (radius: float64, row: float64) -> Circle_Arc {
    arc: Circle_Arc;
    side := circle_side(radius, row);
    if side >= row arc.side = side;
    if row < radius arc.run_first = last_step_at(radius, row + 1) + 1;
    arc.run_last = min(last_step_at(radius, row), row);
    if arc.run_first > arc.run_last arc.run_first, arc.run_last = 0, -1;
    return arc;
}

circle_side :: (radius: float64, step: float64) -> float64 {
    side_at :: (radius: float64, step: float64) -> float64 {
        if step == 0 return radius;
        square := difference_of_squares(radius - 1, step + 1) + 3.75;
        return ifx square >= 0 then min(radius, Math.floor(1.5 + Math.sqrt(square))) else -1;
    }
    if step == 0 return radius;
    return max(side_at(radius, step), side_at(radius, step - 1) - 1);
}

last_step_at :: (radius: float64, side: float64) -> float64 {
    step_at :: (radius: float64, side: float64) -> float64 {
        square := difference_of_squares(radius - 1, side - 1.5) + 3.75;
        return ifx square >= 0 then max(0.0, Math.floor(Math.sqrt(square) - 1)) else 0;
    }
    if side == radius return step_at(radius, side);
    return max(step_at(radius, side), step_at(radius, side + 1) + 1);
}

difference_of_squares :: (a: float64, b: float64) -> float64 {
    return (a - b) * (a + b);
}

turn :: (degrees: float32) -> cosine: float64, sine: float64 {
    angle := cast(float64) degrees * Math.PI64 / 180;
    cosine, sine := Math.cos(angle), Math.sin(angle);
    if Math.abs(sine) < QUARTER_TURN_TOLERANCE return ifx cosine < 0 then -1.0 else 1.0, 0;
    if Math.abs(cosine) < QUARTER_TURN_TOLERANCE return 0, ifx sine < 0 then -1.0 else 1.0;
    return cosine, sine;
}

placement_rows :: (placement: Placement, limit: s64) -> first: s64, end: s64 {
    if placement.width <= 0 || placement.height <= 0 return 0, 0;
    top, bottom := turned_range(placement, placement.pivot.y, placement.sine, placement.cosine);
    first, end := visible(top, bottom, limit);
    return first, end;
}

placement_row :: (placement: Placement, y: s64, limit: s64) -> left: s64, right: s64 {
    first, end := turned_range(placement, placement.pivot.x, placement.cosine, -placement.sine);
    left, right := visible(first, end, limit);
    while left < right && !covers(placement, left, y) left += 1;
    while left < right && !covers(placement, right - 1, y) right -= 1;
    return left, right;
}

turned_range :: (placement: Placement, center: float64, x_factor: float64, y_factor: float64) -> low: float64, high: float64 {
    left := -placement.origin.x * x_factor;
    right := (placement.width - placement.origin.x) * x_factor;
    top := -placement.origin.y * y_factor;
    bottom := (placement.height - placement.origin.y) * y_factor;
    return Math.floor(center + min(left, right) + min(top, bottom)), Math.ceil(center + max(left, right) + max(top, bottom));
}

inside_position :: (placement: Placement, x: s64, y: s64) -> Point {
    across := cast(float64) x + 0.5 - placement.pivot.x;
    down := cast(float64) y + 0.5 - placement.pivot.y;
    return .{
        across * placement.cosine + down * placement.sine + placement.origin.x,
        down * placement.cosine - across * placement.sine + placement.origin.y
    };
}

covers :: (placement: Placement, x: s64, y: s64) -> bool {
    inside := inside_position(placement, x, y);
    return inside.x >= 0 && inside.x < placement.width && inside.y >= 0 && inside.y < placement.height;
}

composite :: (image: *Image, source: Image, cells: Cells, placement: Placement, tint: Color) -> bool, error: string {
    target, target_error := first_level(image.*);
    if target_error return false, target_error;
    level, source_error := first_level(source);
    if source_error return false, source_error;

    region := cells;
    is_visible := region.left < region.right && region.top < region.bottom;
    if is_visible && share_memory(level.data, target.data) {
        copy, copy_error := cut_out(level, region);
        if copy_error return false, copy_error;
        level = copy;
        region = .{0, 0, copy.width, copy.height};
    }
    defer unload_image(level);

    canvas := open_canvas(image);
    if is_visible blend_cells(canvas, level, region, placement, color_normalize(tint));
    return true, "";
}

paint_glyph :: (dst: *Image, glyph: GlyphInfo, placement: Placement, tint: Color) -> error: string {
    picture := glyph.image;
    valid, invalid := is_image_valid(picture);
    if !valid return tprint("Text in images needs a picture of each glyph. That of character % has an error. %", glyph.value, invalid);
    is_mask := picture.format == .UNCOMPRESSED_GRAYSCALE;
    if is_mask {
        white, error := white_with(picture.data, .{picture.width, picture.height});
        if error return error;
        picture = white;
    }
    defer if is_mask unload_image(picture);
    _, error := composite(dst, picture, .{0, 0, picture.width, picture.height}, placement, tint);
    return error;
}

needs_resize :: (cells: Cells, placement: Placement) -> bool {
    columns, rows := cast(float64) (cells.right - cells.left), cast(float64) (cells.bottom - cells.top);
    is_visible := columns > 0 && rows > 0 && placement.width > 0 && placement.height > 0;
    return is_visible && (placement.width != columns || placement.height != rows);
}

composite_smoothly :: (dst: *Image, src: Image, cells: Cells, placement: Placement, tint: Color) -> bool, error: string {
    target, target_error := first_level(dst.*);
    if target_error return false, target_error;
    level, source_error := first_level(src);
    if source_error return false, source_error;
    corner := placement.pivot;
    left, right := visible(corner.x, corner.x + placement.width, target.width);
    top, bottom := visible(corner.y, corner.y + placement.height, target.height);
    if left == right || top == bottom return composite(dst, src, .{}, placement, tint);

    piece, no_piece := cut_out(level, cells);
    if no_piece return false, no_piece;
    defer unload_image(piece);
    scaled, error := blank_image(right - left, bottom - top, level.format);
    if error return false, error;
    defer unload_image(scaled);
    error = resample(piece, scaled, .{left - corner.x, top - corner.y, placement.width, placement.height});
    if error return false, error;
    shown := Placement.{pivot = .{xx left, xx top}, width = scaled.width, height = scaled.height};
    return composite(dst, scaled, .{0, 0, scaled.width, scaled.height}, shown, tint);
}

share_memory :: (a: [] u8, b: [] u8) -> bool {
    return a.data < b.data + b.count && b.data < a.data + a.count;
}

cut_out :: (image: Image, region: Cells) -> Image, error: string {
    width, height := region.right - region.left, region.bottom - region.top;
    piece, error := blank_image(width, height, image.format);
    if error return .{}, error;
    pixel_size := bytes_per_pixel(image.format);
    row_size := width * pixel_size;
    for y: 0..height-1 {
        from := ((region.top + y) * image.width + region.left) * pixel_size;
        memcpy(piece.data.data + y * row_size, image.data.data + from, row_size);
    }
    return piece, "";
}

blend_cells :: (canvas: Canvas, source: Image, region: Cells, placement: Placement, tint: Vector4) {
    sampled, tops, bottoms: [SPAN] Vector4 = ---;
    pixel_size := bytes_per_pixel(source.format);
    columns, rows := region.right - region.left, region.bottom - region.top;
    first, end := placement_rows(placement, canvas.height);
    for y: first..end-1 {
        left, right := placement_row(placement, y, canvas.width);
        while left < right {
            count := min(SPAN, right - left);
            bytes: [] u8 = .{count * pixel_size, cast(*u8) sampled.data};
            for 0..count-1 {
                inside := inside_position(placement, left + it, y);
                x := region.left + cell_at(inside.x, placement.width, columns);
                row := region.top + cell_at(inside.y, placement.height, rows);
                from := (row * source.width + x) * pixel_size;
                memcpy(bytes.data + it * pixel_size, source.data.data + from, pixel_size);
            }
            read_pixels(bytes, source.format, array_view(tops, 0, count));
            pixels := pixel_run(canvas, left, y, count);
            read_pixels(pixels, canvas.format, array_view(bottoms, 0, count));
            for 0..count-1 bottoms[it] = over(tops[it] * tint, bottoms[it]);
            write_pixels(pixels, canvas.format, array_view(bottoms, 0, count));
            left += count;
        }
    }
}

cell_at :: (position: float64, size: float64, cells: s64) -> s64 {
    return min(cast,trunc(s64) (position * cells / size), cells - 1);
}

over :: (top: Vector4, bottom: Vector4) -> Vector4 {
    top_alpha := opacity(top.w);
    if top_alpha == 0 return bottom;
    bottom_weight := opacity(bottom.w) * (1 - top_alpha);
    if bottom_weight == 0 return .{top.x, top.y, top.z, top_alpha};
    alpha := top_alpha + bottom_weight;
    blended := (top * top_alpha + bottom * bottom_weight) / alpha;
    blended.w = alpha;
    return blended;
}

opacity :: (alpha: float32) -> float32 {
    if !(alpha > 0) return 0;
    return min(alpha, 1.0);
}
