#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

GUARD :: 64;
GUARD_BYTE :: 0xa5;
INK :: Color.{250, 120, 30, 200};
PAPER :: Color.{10, 20, 40, 255};
OTHER_INKS :: Color.[.{0, 255, 60, 255}, .{255, 0, 200, 90}, .{20, 90, 255, 0}];

FORMATS :: PixelFormat.[
    .UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4, .UNCOMPRESSED_R8G8B8A8,
    .UNCOMPRESSED_R32, .UNCOMPRESSED_R32G32B32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16, .UNCOMPRESSED_R16G16B16, .UNCOMPRESSED_R16G16B16A16
];

Pair :: struct {
    name: string;
    ours: Image;
    theirs: Raylib.Image;
    our_memory, their_memory: [] u8;
}

seed: u32 = 2463534242;

random_below :: (limit: s64) -> s64 {
    seed ^= seed << 13;
    seed ^= seed >> 17;
    seed ^= seed << 5;
    return seed % limit;
}

random_from :: (low: s64, high: s64) -> s64 {
    return low + random_below(high - low + 1);
}

random_whole :: (low: s64, high: s64) -> float32 {
    return cast(float32) random_from(low, high);
}

random_fraction :: (low: s64, high: s64) -> float32 {
    return random_from(low * 1000, high * 1000) / 1000.0;
}

random_color :: () -> Color {
    return .{cast(u8) random_below(256), cast(u8) random_below(256), cast(u8) random_below(256), cast(u8) random_below(256)};
}

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

their_color :: (color: Color) -> Raylib.Color {
    return .{color.r, color.g, color.b, color.a};
}

their_vector :: (v: Vector2) -> Raylib.Vector2 {
    return .{v.x, v.y};
}

their_rectangle :: (r: Rectangle) -> Raylib.Rectangle {
    return .{r.x, r.y, r.width, r.height};
}

guarded :: (size: s64) -> memory: [] u8, pixels: [] u8 {
    memory := NewArray(size + 2 * GUARD, u8);
    memset(memory.data, GUARD_BYTE, memory.count);
    return memory, array_view(memory, GUARD, size);
}

begin :: (name: string, width: s64, height: s64, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8, paper: Color = PAPER) -> Pair {
    pair: Pair;
    pair.name = name;
    size := width * height * bytes_per_pixel(format);
    our_pixels, their_pixels: [] u8;
    pair.our_memory, our_pixels = guarded(size);
    pair.their_memory, their_pixels = guarded(size);
    pair.ours = .{width = cast(s32) width, height = cast(s32) height, format = format, pixels = our_pixels};
    pixel: [16] u8;
    pixel_size := bytes_per_pixel(format);
    write_pixel(pixel, format, paper);
    for * our_pixels it.* = pixel[it_index % pixel_size];
    memcpy(their_pixels.data, our_pixels.data, size);
    pair.theirs = .{data = their_pixels.data, width = cast(s32) width, height = cast(s32) height, mipmaps = 1,
                    format = xx format};
    return pair;
}

random_pair :: (name: string) -> Pair {
    return begin(name, random_from(1, 40), random_from(1, 40));
}

finish :: (pair: *Pair) {
    for 0..GUARD-1 {
        require(pair.our_memory[it] == GUARD_BYTE && pair.our_memory[pair.our_memory.count - 1 - it] == GUARD_BYTE,
            "% wrote outside the pixels", pair.name);
    }
    array_free(pair.our_memory);
    array_free(pair.their_memory);
}

accepted :: (pair: Pair, ok: bool) {
    require(ok, "% failed", pair.name);
}

our_pixel :: (pair: Pair, x: s64, y: s64) -> Color {
    return read_pixel(pair.ours, cast(s32) x, cast(s32) y);
}

their_pixel :: (pair: Pair, x: s64, y: s64) -> Color {
    size := bytes_per_pixel(pair.ours.format);
    return read_pixel(.{size, cast(*u8) pair.theirs.data + (y * pair.theirs.width + x) * size}, pair.ours.format);
}

same_bytes :: (pair: Pair) -> bool {
    return cast(string) pair.our_memory == cast(string) pair.their_memory;
}

different_pixels :: (pair: Pair) -> s64 {
    if same_bytes(pair) return 0;
    count := 0;
    for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
        if our_pixel(pair, x, y) != their_pixel(pair, x, y) count += 1;
    }
    return count;
}

finish_equal :: (pair: *Pair, details: ..Any) {
    if !same_bytes(pair.*) for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
        ours, theirs := our_pixel(pair.*, x, y), their_pixel(pair.*, x, y);
        require(ours == theirs, "% at %, % of % by % is % instead of %, drawn with %", pair.name, x, y,
            pair.ours.width, pair.ours.height, ours, theirs, details);
    }
    finish(pair);
}

Steps :: struct {
    lowest, highest: s64;
    changed: s64;
    channels: s64;
}

add_steps :: (steps: *Steps, ours: Color, theirs: Color) {
    a := s64.[ours.r, ours.g, ours.b, ours.a];
    b := s64.[theirs.r, theirs.g, theirs.b, theirs.a];
    for a {
        difference := it - b[it_index];
        steps.lowest = min(steps.lowest, difference);
        steps.highest = max(steps.highest, difference);
        steps.channels += 1;
        if difference steps.changed += 1;
    }
}

random_position :: (low: s64, high: s64) -> Vector2 {
    return .{random_whole(low, high), random_whole(low, high)};
}

aim_at :: (v: Vector2) -> Raylib.Vector2 {
    return .{ifx v.x < 0 then v.x - 0.6 else v.x, ifx v.y < 0 then v.y - 0.6 else v.y};
}

compare_pixels :: () {
    for 1..20000 {
        pair := random_pair("paint_pixel");
        x, y := cast(s32) random_from(-5, 45), cast(s32) random_from(-5, 45);
        accepted(pair, paint_pixel(*pair.ours, x, y, INK));
        Raylib.ImageDrawPixel(*pair.theirs, x, y, their_color(INK));
        position := Vector2.{random_fraction(-5, 45), random_fraction(-5, 45)};
        accepted(pair, paint_pixel(*pair.ours, position, BLUE));
        Raylib.ImageDrawPixelV(*pair.theirs, their_vector(position), their_color(BLUE));
        finish_equal(*pair, x, y, position);
    }
    for format: FORMATS {
        pair := begin("clear_image", 7, 5, format);
        accepted(pair, clear_image(*pair.ours, .{255, 0, 0, 0}));
        Raylib.ImageClearBackground(*pair.theirs, .{255, 0, 0, 0});
        finish_equal(*pair, format);
    }
    print("Pixels 20000 images, clearing 13 formats, equal\n");
}

compare_lines :: () {
    for 1..20000 {
        pair := random_pair("paint_line");
        start, end := random_position(-30, 70), random_position(-30, 70);
        if it % 4 == 0 start, end = random_position(-16000, 16000), random_position(-16000, 16000);
        accepted(pair, paint_line(*pair.ours, start, end, INK));
        Raylib.ImageDrawLine(*pair.theirs, xx start.x, xx start.y, xx end.x, xx end.y, their_color(INK));
        finish_equal(*pair, start, end);
    }

    moved := 0;
    for 1..20000 {
        pair := random_pair("paint_line with fractions");
        low := ifx it % 2 then 0 else -30;
        start := Vector2.{random_fraction(low, 60), random_fraction(low, 60)};
        end := Vector2.{random_fraction(low, 60), random_fraction(low, 60)};
        accepted(pair, paint_line(*pair.ours, start, end, INK));
        Raylib.ImageDrawLineV(*pair.theirs, their_vector(start), their_vector(end), their_color(INK));
        if it % 2 {
            finish_equal(*pair, start, end);
            continue;
        }
        if different_pixels(pair) moved += 1;
        finish(*pair);

        pair = random_pair("paint_line rounded to the nearest pixel");
        accepted(pair, paint_line(*pair.ours, start, end, INK));
        Raylib.ImageDrawLine(*pair.theirs, cast,trunc(s32) floor(start.x + 0.5), cast,trunc(s32) floor(start.y + 0.5),
            cast,trunc(s32) floor(end.x + 0.5), cast,trunc(s32) floor(end.y + 0.5), their_color(INK));
        finish_equal(*pair, start, end);
    }

    for 1..20000 {
        pair := random_pair("paint_line with a thickness");
        start, end := random_position(-30, 70), random_position(-30, 70);
        if start.x == end.x && start.y == end.y end.x += 1;
        thickness := cast(s32) random_from(1, 14);
        accepted(pair, paint_line(*pair.ours, start, end, INK, thickness));
        Raylib.ImageDrawLineEx(*pair.theirs, aim_at(start), aim_at(end), thickness, their_color(INK));
        finish_equal(*pair, start, end, thickness);
    }

    for 1..5000 {
        pair := random_pair("paint_line_strip");
        points: [7] Vector2;
        for * points it.* = .{random_fraction(0, 60), random_fraction(0, 60)};
        count := random_below(points.count + 1);
        accepted(pair, paint_line_strip(*pair.ours, array_view(points, 0, count), INK));
        Raylib.ImageDrawLineStrip(*pair.theirs, cast(*Raylib.Vector2) points.data, cast(s32) count, their_color(INK));
        finish_equal(*pair, points, count);
    }
    print("Lines 65000 images equal, % of 10000 differ from ImageDrawLineV when a coordinate is negative\n", moved);
}

side_of :: (a: Vector2, b: Vector2, x: s64, y: s64) -> float64 {
    return (cast(float64) b.x - a.x) * (y - cast(float64) a.y) - (cast(float64) b.y - a.y) * (x - cast(float64) a.x);
}

in_triangle :: (a: Vector2, b: Vector2, c: Vector2, x: s64, y: s64) -> bool {
    if x < min(a.x, b.x, c.x) || x > max(a.x, b.x, c.x) || y < min(a.y, b.y, c.y) || y > max(a.y, b.y, c.y) return false;
    first, second, third := side_of(a, b, x, y), side_of(b, c, x, y), side_of(c, a, x, y);
    return (first >= 0 && second >= 0 && third >= 0) || (first <= 0 && second <= 0 && third <= 0);
}

compare_triangles :: () {
    for 1..20000 {
        pair := random_pair("paint_triangle");
        a, b, c := random_position(-30, 70), random_position(-30, 70), random_position(-30, 70);
        if it % 5 == 0 c = .{2 * b.x - a.x, 2 * b.y - a.y};
        if it % 50 == 0 c = a;
        accepted(pair, paint_triangle(*pair.ours, a, b, c, INK));
        Raylib.ImageDrawTriangle(*pair.theirs, their_vector(a), their_vector(b), their_vector(c), their_color(INK));
        finish_equal(*pair, a, b, c);

        pair = random_pair("paint_triangle_lines");
        a = .{random_fraction(-30, 70), random_fraction(-30, 70)};
        accepted(pair, paint_triangle_lines(*pair.ours, a, b, c, INK));
        Raylib.ImageDrawTriangleLines(*pair.theirs, their_vector(a), their_vector(b), their_vector(c), their_color(INK));
        finish_equal(*pair, a, b, c);
    }

    for 1..5000 {
        points: [7] Vector2;
        for * points it.* = random_position(-10, 50);
        count := random_below(points.count + 1);
        pair := random_pair("paint_triangle_fan");
        accepted(pair, paint_triangle_fan(*pair.ours, array_view(points, 0, count), INK));
        Raylib.ImageDrawTriangleFan(*pair.theirs, cast(*Raylib.Vector2) points.data, cast(s32) count, their_color(INK));
        finish_equal(*pair, points, count);
        pair = random_pair("paint_triangle_strip");
        accepted(pair, paint_triangle_strip(*pair.ours, array_view(points, 0, count), INK));
        Raylib.ImageDrawTriangleStrip(*pair.theirs, cast(*Raylib.Vector2) points.data, cast(s32) count, their_color(INK));
        finish_equal(*pair, points, count);
    }

    wrong, covered := 0, 0;
    for 1..5000 {
        pair := begin("paint_triangle with quarter steps", 40, 30);
        corners: [3] Vector2;
        for * corners it.* = .{random_from(-40, 200) / 4.0, random_from(-40, 160) / 4.0};
        accepted(pair, paint_triangle(*pair.ours, corners[0], corners[1], corners[2], INK));
        Raylib.ImageDrawTriangle(*pair.theirs, their_vector(corners[0]), their_vector(corners[1]),
            their_vector(corners[2]), their_color(INK));
        for y: 0..29 for x: 0..39 {
            inside := in_triangle(corners[0], corners[1], corners[2], x, y);
            require((our_pixel(pair, x, y) == INK) == inside, "pixel %, % of triangle % is inside: %", x, y, corners, inside);
            if inside covered += 1;
            if (their_pixel(pair, x, y) == INK) != inside wrong += 1;
        }
        finish(*pair);
    }
    print("Triangles 50000 images equal, raylib misplaces % pixels where % are inside triangles with fractions\n", wrong, covered);
}

compare_triangle_gradients :: () {
    steps: Steps;
    for 1..5000 {
        pair := random_pair("paint_triangle with three colors");
        a, b, c := random_position(-10, 50), random_position(-10, 50), random_position(-10, 50);
        if (b.x - a.x) * (c.y - a.y) == (c.x - a.x) * (b.y - a.y) { finish(*pair); continue; }
        inks := Color.[random_color(), random_color(), random_color()];
        accepted(pair, paint_triangle(*pair.ours, a, b, c, inks[0], inks[1], inks[2]));
        Raylib.ImageDrawTriangleGradient(*pair.theirs, their_vector(a), their_vector(b), their_vector(c),
            their_color(inks[0]), their_color(inks[1]), their_color(inks[2]));
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            if in_triangle(a, b, c, x, y) add_steps(*steps, our_pixel(pair, x, y), their_pixel(pair, x, y));
            else require(our_pixel(pair, x, y) == PAPER, "a gradient left triangle % % % at %, %", a, b, c, x, y);
        }
        finish(*pair);
    }
    require(steps.lowest >= 0 && steps.highest <= 4, "triangle gradients differ by % to % steps", steps.lowest, steps.highest);
    print("Triangle gradients % channels, % are up to % steps higher\n", steps.channels, steps.changed, steps.highest);
}

compare_rectangles :: () {
    for 1..20000 {
        pair := random_pair("paint_rectangle");
        rectangle := Rectangle.{random_whole(-20, 50), random_whole(-20, 50), random_whole(1, 60), random_whole(1, 60)};
        accepted(pair, paint_rectangle(*pair.ours, rectangle, INK));
        Raylib.ImageDrawRectangleRec(*pair.theirs, their_rectangle(rectangle), their_color(INK));
        finish_equal(*pair, rectangle);
    }

    short := 0;
    for 1..5000 {
        rectangle := Rectangle.{random_fraction(-20, 50), random_fraction(-20, 50), random_fraction(1, 40), random_fraction(1, 40)};
        if rectangle.x + rectangle.width < 1 || rectangle.y + rectangle.height < 1 continue;
        pair := random_pair("paint_rectangle with fractions");
        roomy := begin("roomy", 91, 91);
        accepted(pair, paint_rectangle(*pair.ours, rectangle, INK));
        Raylib.ImageDrawRectangleRec(*pair.theirs, their_rectangle(rectangle), their_color(INK));
        Raylib.ImageDrawRectangleRec(*roomy.theirs, their_rectangle(rectangle), their_color(INK));
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            require(our_pixel(pair, x, y) == their_pixel(roomy, x, y), "rectangle % differs at %, %", rectangle, x, y);
        }
        if different_pixels(pair) short += 1;
        finish(*pair);
        finish(*roomy);
    }

    for 1..20000 {
        pair := random_pair("paint_rectangle_lines");
        rectangle := Rectangle.{random_whole(-20, 50), random_whole(-20, 50), random_whole(2, 60), random_whole(2, 60)};
        most := cast,trunc(s64) min(rectangle.width, rectangle.height) / 2;
        thickness := cast(s32) random_from(1, most);
        if thickness * 2 == rectangle.width || thickness * 2 == rectangle.height thickness -= 1;
        if thickness < 1 { finish(*pair); continue; }
        accepted(pair, paint_rectangle_lines(*pair.ours, rectangle, INK, thickness));
        Raylib.ImageDrawRectangleLinesEx(*pair.theirs, their_rectangle(rectangle), thickness, their_color(INK));
        finish_equal(*pair, rectangle, thickness);
    }
    print("Rectangles equal, raylib cuts % of 5000 with fractions short at the right or bottom\n", short);
}

edge_distance :: (rectangle: Rectangle, origin: Vector2, radians: float64, x: s64, y: s64) -> float64 {
    across := x + 0.5 - rectangle.x - origin.x;
    down := y + 0.5 - rectangle.y - origin.y;
    column := across * cos(radians) + down * sin(radians) + origin.x;
    row := down * cos(radians) - across * sin(radians) + origin.y;
    return min(abs(column), abs(column - rectangle.width), abs(row), abs(row - rectangle.height));
}

compare_turned_rectangles :: () {
    on_edge, painted := 0, 0;
    for 1..10000 {
        pair := random_pair("paint_rectangle with an angle");
        rectangle := Rectangle.{random_fraction(-20, 50), random_fraction(-20, 50), random_fraction(0, 40), random_fraction(0, 40)};
        origin := Vector2.{random_fraction(-10, 40), random_fraction(-10, 40)};
        degrees := random_fraction(-400, 400);
        if it % 4 == 0 {
            rectangle = .{random_whole(-20, 50), random_whole(-20, 50), random_whole(0, 40), random_whole(0, 40)};
            origin = random_position(-10, 40);
            degrees = 90.0 * random_whole(-5, 5);
        }
        radians := degrees * PI / 180;
        accepted(pair, paint_rectangle(*pair.ours, rectangle, INK, radians, origin));
        Raylib.ImageDrawRectanglePro(*pair.theirs, their_rectangle(rectangle), their_vector(origin), degrees, their_color(INK));
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            ours, theirs := our_pixel(pair, x, y), their_pixel(pair, x, y);
            if ours == INK painted += 1;
            if ours == theirs continue;
            on_edge += 1;
            require(edge_distance(rectangle, origin, radians, x, y) < 0.0001,
                "rectangle % turned by % around % is % at %, %", rectangle, degrees, origin, ours, x, y);
        }
        finish(*pair);
    }
    print("Turned rectangles % pixels, % differ with a center on an edge\n", painted, on_edge);
}

compare_rectangle_gradients :: () {
    steps: Steps;
    for 1..5000 {
        pair := random_pair("paint_rectangle with four colors");
        rectangle := Rectangle.{random_fraction(-20, 40), random_fraction(-20, 40), random_fraction(-2, 60), random_fraction(-2, 60)};
        inks := Color.[random_color(), random_color(), random_color(), random_color()];
        accepted(pair, paint_rectangle(*pair.ours, rectangle, inks[0], inks[1], inks[2], inks[3]));
        Raylib.ImageDrawRectangleGradientEx(*pair.theirs, their_rectangle(rectangle),
            their_color(inks[0]), their_color(inks[1]), their_color(inks[2]), their_color(inks[3]));
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            add_steps(*steps, our_pixel(pair, x, y), their_pixel(pair, x, y));
        }
        finish(*pair);
    }
    require(steps.lowest >= 0 && steps.highest <= 1, "rectangle gradients differ by % to % steps", steps.lowest, steps.highest);
    print("Rectangle gradients % channels, % are one step higher\n", steps.channels, steps.changed);
}

compare_circles :: () {
    for radius: 0..cast(s32) 300 {
        pair := begin("paint_circle", 640, 620);
        center := Vector2.{310, 305};
        accepted(pair, paint_circle(*pair.ours, center, cast(float32) radius, INK));
        Raylib.ImageDrawCircle(*pair.theirs, 310, 305, radius, their_color(INK));
        accepted(pair, paint_circle_lines(*pair.ours, center, cast(float32) radius, BLUE));
        Raylib.ImageDrawCircleLines(*pair.theirs, 310, 305, radius, their_color(BLUE));
        finish_equal(*pair, radius);
    }
    for 1..20000 {
        pair := random_pair("paint_circle and paint_circle_lines");
        center := Vector2.{random_fraction(-30, 70), random_fraction(-30, 70)};
        radius := cast(s32) random_from(0, 60);
        if it % 10 == 0 {
            center = random_position(-20000, 20000);
            radius = cast,trunc(s32) sqrt(center.x * center.x + center.y * center.y) - cast(s32) random_from(-20, 40);
        }
        accepted(pair, paint_circle(*pair.ours, center, cast(float32) radius, INK));
        Raylib.ImageDrawCircleV(*pair.theirs, their_vector(center), radius, their_color(INK));
        accepted(pair, paint_circle_lines(*pair.ours, center, cast(float32) radius, BLUE));
        Raylib.ImageDrawCircleLinesV(*pair.theirs, their_vector(center), radius, their_color(BLUE));
        finish_equal(*pair, center, radius);
    }

    steps: Steps;
    on_edge := 0;
    for 1..5000 {
        pair := random_pair("paint_circle with two colors");
        center := Vector2.{random_fraction(-10, 50), random_fraction(-10, 50)};
        radius := random_fraction(-1, 40);
        inner, outer := random_color(), random_color();
        accepted(pair, paint_circle(*pair.ours, center, radius, inner, outer));
        Raylib.ImageDrawCircleGradient(*pair.theirs, their_vector(center), radius, their_color(inner), their_color(outer));
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            across, down := x + 0.5 - cast(float64) center.x, y + 0.5 - cast(float64) center.y;
            if abs(sqrt(across * across + down * down) - radius) < 0.0001 {
                on_edge += 1;
                continue;
            }
            add_steps(*steps, our_pixel(pair, x, y), their_pixel(pair, x, y));
        }
        finish(*pair);
    }
    require(steps.lowest >= 0 && steps.highest <= 1, "circle gradients differ by % to % steps", steps.lowest, steps.highest);
    print("Circles equal, gradients % channels, % are one step higher, % pixels on an edge left out\n",
        steps.channels, steps.changed, on_edge);
}

compare_formats :: () {
    grays: Steps;
    for format: FORMATS for 1..400 {
        pair := begin("a shape in every format", random_from(1, 40), random_from(1, 40), format);
        ink := their_color(INK);
        a, b, c := random_position(-5, 45), random_position(-5, 45), random_position(-5, 45);
        rectangle := Rectangle.{a.x, a.y, random_whole(1, 30), random_whole(1, 30)};
        if it % 4 == {
            case 0;
                accepted(pair, paint_line(*pair.ours, a, b, INK));
                Raylib.ImageDrawLine(*pair.theirs, xx a.x, xx a.y, xx b.x, xx b.y, ink);
            case 1;
                accepted(pair, paint_triangle(*pair.ours, a, b, c, INK));
                Raylib.ImageDrawTriangle(*pair.theirs, their_vector(a), their_vector(b), their_vector(c), ink);
            case 2;
                accepted(pair, paint_rectangle(*pair.ours, rectangle, INK));
                Raylib.ImageDrawRectangleRec(*pair.theirs, their_rectangle(rectangle), ink);
            case 3;
                accepted(pair, paint_circle(*pair.ours, a, 12, INK));
                Raylib.ImageDrawCircleV(*pair.theirs, their_vector(a), 12, ink);
        }
        paper := read_back(PAPER, format);
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            ours, theirs := our_pixel(pair, x, y), their_pixel(pair, x, y);
            require((ours == paper) == (theirs == paper), "% covers %, % differently in %", pair.name, x, y, format);
            if ours == paper continue;
            require(ours == read_back(INK, format), "% stored % in %", pair.name, ours, format);
            is_gray := format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_GRAY_ALPHA || format == .UNCOMPRESSED_R32 || format == .UNCOMPRESSED_R16;
            require(ours == theirs || is_gray, "% stored % instead of % in %", pair.name, ours, theirs, format);
            if is_gray && ours.r != theirs.r add_steps(*grays, .{ours.r, 0, 0, 0}, .{theirs.r, 0, 0, 0});
        }
        finish(*pair);
    }
    require(grays.lowest >= 0 && grays.highest <= 1, "gray differs by % to % steps", grays.lowest, grays.highest);
    print("Formats 5200 images cover the same pixels, % gray pixels are one step higher\n", grays.changed);
}

read_back :: (color: Color, format: PixelFormat) -> Color {
    bytes: [16] u8;
    write_pixel(bytes, format, color);
    return read_pixel(bytes, format);
}

picture :: (width: s64, height: s64, translucent: bool, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> ours: Image, theirs: Raylib.Image {
    image := create_image(cast(s32) width, cast(s32) height, format = format);
    for y: 0..image.height-1 for x: 0..image.width-1 {
        color := random_color();
        if !translucent color.a = 255;
        write_pixel(array_view(image.pixels, (y * image.width + x) * bytes_per_pixel(format)), format, color);
    }
    return image, .{data = image.pixels.data, width = image.width, height = image.height, mipmaps = 1, format = xx format};
}

without_fraction :: (position: Vector2) -> Vector2 {
    return .{cast(float32) cast(s64) position.x, cast(float32) cast(s64) position.y};
}

compare_whole_images :: () {
    for 1..10000 {
        source, their_source := picture(random_from(1, 30), random_from(1, 30), false);
        pair := random_pair("paint_image");
        position := random_position(-35, 45);
        accepted(pair, paint_image(*pair.ours, source, position));
        Raylib.ImageDrawImage(*pair.theirs, their_source, xx position.x, xx position.y, Raylib.WHITE);
        finish_equal(*pair, position);

        pair = random_pair("paint_image with a region");
        left, top := random_below(source.width), random_below(source.height);
        region := Rectangle.{cast(float32) left, cast(float32) top,
            random_whole(1, source.width - left), random_whole(1, source.height - top)};
        accepted(pair, paint_image(*pair.ours, source, region, .{position.x, position.y, region.width, region.height}));
        Raylib.ImageDrawImageRec(*pair.theirs, their_source, their_rectangle(region), their_vector(position), Raylib.WHITE);
        finish_equal(*pair, region, position);

        pair = random_pair("paint_image with a pivot and no angle");
        origin := random_position(-20, 20);
        destination := Rectangle.{position.x, position.y, region.width, region.height};
        accepted(pair, paint_image(*pair.ours, source, region, destination, origin = origin));
        Raylib.ImageDrawImagePro(*pair.theirs, their_source, their_rectangle(region), their_rectangle(destination),
            their_vector(origin), 0, Raylib.WHITE);
        finish_equal(*pair, region, position, origin);

        pair = begin("paint_image with a region and fractions", 91, 91);
        position = .{random_fraction(0, 60), random_fraction(0, 60)};
        accepted(pair, paint_image(*pair.ours, source, region, .{position.x, position.y, region.width, region.height}));
        Raylib.ImageDrawImageRec(*pair.theirs, their_source, their_rectangle(region), their_vector(position), Raylib.WHITE);
        finish_equal(*pair, region, position);

        pair = random_pair("paint_image with a region before the first pixel");
        position = .{random_fraction(-30, 0), random_fraction(-30, 0)};
        accepted(pair, paint_image(*pair.ours, source, region, .{position.x, position.y, region.width, region.height}));
        Raylib.ImageDrawImageRec(*pair.theirs, their_source, their_rectangle(region), their_vector(without_fraction(position)), Raylib.WHITE);
        finish_equal(*pair, region, position);
        release_image(*source);
    }

    steps: Steps;
    for 1..5000 {
        source, their_source := picture(random_from(1, 30), random_from(1, 30), true);
        pair := random_pair("paint_image with a tint");
        position := random_position(-20, 30);
        tint := random_color();
        accepted(pair, paint_image(*pair.ours, source, position, tint));
        Raylib.ImageDrawImage(*pair.theirs, their_source, xx position.x, xx position.y, their_color(tint));
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            add_steps(*steps, our_pixel(pair, x, y), their_pixel(pair, x, y));
        }
        finish(*pair);
        release_image(*source);
    }
    require(steps.lowest >= -2 && steps.highest <= 2, "tinted images differ by % to % steps", steps.lowest, steps.highest);
    print("Images 50000 equal, tinted % channels, % differ by % to % steps\n", steps.channels, steps.changed, steps.lowest, steps.highest);
}

compare_turned_images :: () {
    on_edge, painted := 0, 0;
    for 1..10000 {
        source, their_source := picture(random_from(1, 30), random_from(1, 30), false);
        pair := random_pair("paint_image with a scale and an angle");
        position := Vector2.{random_fraction(-20, 50), random_fraction(-20, 50)};
        scale := random_fraction(-3, 3);
        degrees := random_fraction(-400, 400);
        if it % 4 == 0 {
            position = random_position(-20, 50);
            degrees = 90.0 * random_whole(-5, 5);
            scale = random_whole(1, 4);
        }
        if scale == 0 scale = 1;
        radians := degrees * PI / 180;
        accepted(pair, paint_image(*pair.ours, source, position, WHITE, scale, radians));
        Raylib.ImageDrawImageEx(*pair.theirs, their_source, their_vector(position), degrees, scale, Raylib.WHITE);
        for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
            ours, theirs := our_pixel(pair, x, y), their_pixel(pair, x, y);
            if ours != PAPER painted += 1;
            if ours == theirs continue;
            on_edge += 1;
            across, down := x + 0.5 - cast(float64) position.x, y + 0.5 - cast(float64) position.y;
            column := (across * cos(radians) + down * sin(radians)) / scale;
            row := (down * cos(radians) - across * sin(radians)) / scale;
            nearest_edge := min(abs(column - floor(column + 0.5)), abs(row - floor(row + 0.5)));
            require(nearest_edge * abs(scale) < 0.0001, "an image scaled by % and turned by % at % is % instead of % at %, %",
                scale, degrees, position, ours, theirs, x, y);
        }
        finish(*pair);
        release_image(*source);
    }
    print("Turned images % pixels, % differ with a center between two source pixels\n", painted, on_edge);
}

compare_fitted_images :: () {
    for 1..5000 {
        source, their_source := picture(random_from(1, 30), random_from(1, 30), false);
        clear_image(*source, GREEN);
        pair := random_pair("paint_image fitted to a destination");
        region := Rectangle.{random_whole(-10, 25), random_whole(-10, 25), random_whole(1, 40), random_whole(1, 40)};
        reaches_source := region.x + region.width > 0 && region.x < source.width &&
            region.y + region.height > 0 && region.y < source.height;
        destination := Rectangle.{random_whole(-20, 40), random_whole(-20, 40), random_whole(1, 50), random_whole(1, 50)};
        accepted(pair, paint_image(*pair.ours, source, region, destination));
        if reaches_source Raylib.ImageDrawImagePro(*pair.theirs, their_source, their_rectangle(region),
            their_rectangle(destination), .{}, 0, Raylib.WHITE);
        finish_equal(*pair, region, destination);
        release_image(*source);
    }
    print("Fitted images 5000 cover the same pixels\n");
}

paint_smoothed :: (image: *Image, source: Image, region: Rectangle, destination: Rectangle) -> bool, string {
    inside := get_collision_rec(region, .{0, 0, xx source.width, xx source.height});
    piece, error := image_region(source, inside);
    if error return false, error;
    defer release_image(*piece);
    resized, resize_error := resize_image(*piece, cast(s32) destination.width, cast(s32) destination.height);
    if !resized return false, resize_error;
    painted, paint_error := paint_image(image, piece, .{0, 0, xx piece.width, xx piece.height}, destination);
    return painted, paint_error;
}

compare_smoothed_images :: () {
    steps: Steps;
    for 1..2000 {
        source, their_source := picture(random_from(2, 30), random_from(2, 30), false);
        pair := random_pair("a smoothed region");
        x, y := random_below(source.width), random_below(source.height);
        left, top := random_from(-10, x), random_from(-10, y);
        region := Rectangle.{cast(float32) left, cast(float32) top,
                             random_whole(x - left + 1, 40), random_whole(y - top + 1, 40)};
        position := Vector2.{random_fraction(-20, 40), random_fraction(-20, 40)};
        destination := Rectangle.{position.x, position.y, random_fraction(1, 50), random_fraction(1, 50)};
        accepted(pair, paint_smoothed(*pair.ours, source, region, destination));
        whole := without_fraction(position);
        size := without_fraction(.{destination.width, destination.height});
        Raylib.ImageDrawImagePro(*pair.theirs, their_source, their_rectangle(region),
            .{whole.x, whole.y, size.x, size.y}, .{}, 0, Raylib.WHITE);
        for row: 0..pair.ours.height-1 for column: 0..pair.ours.width-1 {
            add_steps(*steps, our_pixel(pair, column, row), their_pixel(pair, column, row));
        }
        finish(*pair);
        release_image(*source);
    }
    require(steps.lowest >= -1 && steps.highest <= 1, "smoothed regions differ by % to % steps", steps.lowest, steps.highest);
    print("Smoothed regions 2000, % of % channels differ by one step\n", steps.changed, steps.channels);
}

compare_image_formats :: () {
    bytes, packed: Steps;
    for source_format: FORMATS for format: FORMATS {
        ignored_by_raylib := format >= .UNCOMPRESSED_R32;
        if ignored_by_raylib continue;
        is_packed := format == .UNCOMPRESSED_R5G6B5 || format == .UNCOMPRESSED_R5G5B5A1 || format == .UNCOMPRESSED_R4G4B4A4;
        steps := ifx is_packed then *packed else *bytes;
        for 1..20 {
            source, their_source := picture(9, 7, true, source_format);
            pair := begin("paint_image between formats", 12, 9, format);
            accepted(pair, paint_image(*pair.ours, source, .{2, 1}));
            Raylib.ImageDrawImage(*pair.theirs, their_source, 2, 1, Raylib.WHITE);
            for y: 0..pair.ours.height-1 for x: 0..pair.ours.width-1 {
                ours, theirs := our_pixel(pair, x, y), their_pixel(pair, x, y);
                add_steps(steps, ours, theirs);
                one_step: Steps;
                add_steps(*one_step, ours, theirs);
                limit := ifx format == .UNCOMPRESSED_R4G4B4A4 then 17 else 9;
                if is_packed require(one_step.lowest >= -limit && one_step.highest <= limit,
                    "% on % is % instead of %", source_format, format, ours, theirs);
            }
            finish(*pair);
            release_image(*source);
        }
    }
    require(bytes.lowest >= -2 && bytes.highest <= 3, "images in 8-bit formats differ by % to % steps", bytes.lowest, bytes.highest);
    print("Image formats % of % 8-bit channels differ by % to %, % of % packed channels by one step\n",
        bytes.changed, bytes.channels, bytes.lowest, bytes.highest, packed.changed, packed.channels);
}

main :: () {
    Raylib.SetTraceLogLevel(xx 7);
    compare_pixels();
    compare_lines();
    compare_triangles();
    compare_triangle_gradients();
    compare_rectangles();
    compare_turned_rectangles();
    compare_rectangle_gradients();
    compare_circles();
    compare_formats();
    compare_whole_images();
    compare_turned_images();
    compare_fitted_images();
    compare_smoothed_images();
    compare_image_formats();
    print("PASS image_paint_raylib\n");
}
