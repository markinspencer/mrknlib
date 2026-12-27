draw_point_3d :: (position: Vector3, color: Color) -> bool, string {
    error := shape_3d_error("draw_point_3d", color, position.x, position.y, position.z);
    if !error error = append_lines_3d(.[position, position + POINT], color);
    return !error, error;
}

draw_circle_3d :: (center: Vector3, radius: float32, rotation_axis: Vector3, rotation_angle: float32,
                   color: Color) -> bool, string {
    error := shape_3d_error("draw_circle_3d", color, center.x, center.y, center.z, radius,
                            rotation_axis.x, rotation_axis.y, rotation_axis.z, rotation_angle);
    if error return false, error;
    scratch();
    radians := rotation_angle * Math.PI / 180;
    up := vector3_rotate_by_axis_angle(UP, rotation_axis, radians);
    right := vector3_rotate_by_axis_angle(RIGHT, rotation_axis, radians);
    circle := Rim.[.{.[center.x, center.y, center.z], radius, .NONE}];
    error = append_wires(circle, CIRCLE_SIDES, up, right, color);
    return !error, error;
}

draw_triangle_strip_3d :: (points: [] Vector3, color: Color) -> bool, string {
    numbers: [] float32 = .{3 * points.count, cast(*float32) points.data};
    error := shape_3d_error("draw_triangle_strip_3d", color, ..numbers);
    if error return false, error;
    if points.count < 3 return false, "draw_triangle_strip_3d() needs at least 3 points.";
    scratch();
    triangles := corner_list(3 * points.count);
    for 2..points.count - 1 {
        first, second := points[it - 2], points[it - 1];
        if it & 1 first, second = second, first;
        array_add(*triangles, points[it], first, second);
    }
    error = append_triangles_3d(triangles, color);
    return !error, error;
}

draw_cube :: (position: Vector3, width: float32, height: float32, length: float32, color: Color) -> bool, string {
    return draw_cube(position, .{width, height, length}, color);
}

draw_cube :: (position: Vector3, size: Vector3, color: Color) -> bool, string {
    error := shape_3d_error("draw_cube", color, position.x, position.y, position.z, size.x, size.y, size.z);
    if error return false, error;
    if is_inside_out(size) return true, "";
    corners := cube_corners(position, size);
    triangles: [CUBE_FACES.count * QUAD_CORNERS.count] Vector3;
    for * triangles {
        face := CUBE_FACES[it_index / QUAD_CORNERS.count];
        it.* = corners[face[QUAD_CORNERS[it_index % QUAD_CORNERS.count]]];
    }
    error = append_triangles_3d(triangles, color);
    return !error, error;
}

draw_cube_wires :: (position: Vector3, width: float32, height: float32, length: float32, color: Color) -> bool, string {
    return draw_cube_wires(position, .{width, height, length}, color);
}

draw_cube_wires :: (position: Vector3, size: Vector3, color: Color) -> bool, string {
    error := shape_3d_error("draw_cube_wires", color, position.x, position.y, position.z, size.x, size.y, size.z);
    if error return false, error;
    corners := cube_corners(position, size);
    lines: [CUBE_EDGES.count] Vector3;
    for * lines it.* = corners[CUBE_EDGES[it_index]];
    error = append_lines_3d(lines, color);
    return !error, error;
}

draw_sphere :: (center: Vector3, radius: float32, color: Color) -> bool, string {
    return draw_sphere(center, radius, SPHERE_RINGS, SPHERE_SLICES, color);
}

draw_sphere :: (center: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string {
    error := shape_3d_error("draw_sphere", color, center.x, center.y, center.z, radius);
    if !error error = parts_error(rings, slices);
    if error return false, error;
    if rings <= 0 || slices <= 0 return true, "";
    scratch();
    error = append_solid(sphere_rims(center, radius, rings), slices, RIGHT, TOWARD_VIEWER, color);
    return !error, error;
}

draw_sphere_wires :: (center: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string {
    error := shape_3d_error("draw_sphere_wires", color, center.x, center.y, center.z, radius);
    if !error error = parts_error(rings, slices);
    if error return false, error;
    if rings <= 0 || slices <= 0 return true, "";
    scratch();
    error = append_wires(sphere_rims(center, radius, rings), slices, RIGHT, TOWARD_VIEWER, color);
    return !error, error;
}

draw_cylinder :: (position: Vector3, radius_top: float32, radius_bottom: float32, height: float32, sides: s64,
                  color: Color) -> bool, string {
    error := shape_3d_error("draw_cylinder", color, position.x, position.y, position.z, radius_top, radius_bottom, height);
    if !error error = parts_error(sides);
    if error return false, error;
    if height < 0 return true, "";
    scratch();
    top, bottom := standing_ends(position, height, radius_top, radius_bottom);
    error = append_cylinder(top, bottom, sides, TOWARD_VIEWER, LEFT, color);
    return !error, error;
}

draw_cylinder :: (start: Vector3, end: Vector3, start_radius: float32, end_radius: float32, sides: s64,
                  color: Color) -> bool, string {
    error := shape_3d_error("draw_cylinder", color, start.x, start.y, start.z, end.x, end.y, end.z, start_radius, end_radius);
    if !error error = parts_error(sides);
    if error return false, error;
    if start == end return true, "";
    scratch();
    _, first_axis, second_axis := axes_between(start, end);
    top := Rim.{.[end.x, end.y, end.z], end_radius, .NONE};
    bottom := Rim.{.[start.x, start.y, start.z], start_radius, .NONE};
    error = append_cylinder(top, bottom, sides, first_axis, second_axis, color);
    return !error, error;
}

draw_cylinder_wires :: (position: Vector3, radius_top: float32, radius_bottom: float32, height: float32, sides: s64,
                        color: Color) -> bool, string {
    error := shape_3d_error("draw_cylinder_wires", color, position.x, position.y, position.z, radius_top, radius_bottom,
                            height);
    if !error error = parts_error(sides);
    if error return false, error;
    scratch();
    top, bottom := standing_ends(position, height, radius_top, radius_bottom);
    error = append_wires(.[top, bottom], max(sides, FEWEST_SIDES), TOWARD_VIEWER, LEFT, color);
    return !error, error;
}

draw_cylinder_wires :: (start: Vector3, end: Vector3, start_radius: float32, end_radius: float32, sides: s64,
                        color: Color) -> bool, string {
    error := shape_3d_error("draw_cylinder_wires", color, start.x, start.y, start.z, end.x, end.y, end.z,
                            start_radius, end_radius);
    if !error error = parts_error(sides);
    if error return false, error;
    if start == end return true, "";
    scratch();
    _, first_axis, second_axis := axes_between(start, end);
    top := Rim.{.[end.x, end.y, end.z], end_radius, .NONE};
    bottom := Rim.{.[start.x, start.y, start.z], start_radius, .NONE};
    error = append_wires(.[top, bottom], max(sides, FEWEST_SIDES), first_axis, second_axis, color);
    return !error, error;
}

draw_capsule :: (start: Vector3, end: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string {
    drawn_rings, drawn_slices := max(rings, 1), max(slices, FEWEST_SIDES);
    error := shape_3d_error("draw_capsule", color, start.x, start.y, start.z, end.x, end.y, end.z, radius);
    if !error error = parts_error(drawn_rings, drawn_slices);
    if error return false, error;
    scratch();
    rims, first_axis, second_axis := capsule_rims(start, end, radius, drawn_rings);
    error = append_solid(rims, drawn_slices, first_axis, second_axis, color);
    return !error, error;
}

draw_capsule_wires :: (start: Vector3, end: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string {
    drawn_rings, drawn_slices := max(rings, 1), max(slices, FEWEST_SIDES);
    error := shape_3d_error("draw_capsule_wires", color, start.x, start.y, start.z, end.x, end.y, end.z, radius);
    if !error error = parts_error(drawn_rings, drawn_slices);
    if error return false, error;
    scratch();
    rims, first_axis, second_axis := capsule_rims(start, end, radius, drawn_rings);
    error = append_wires(rims, drawn_slices, first_axis, second_axis, color);
    return !error, error;
}

draw_plane :: (center: Vector3, size: Vector2, color: Color) -> bool, string {
    error := shape_3d_error("draw_plane", color, center.x, center.y, center.z, size.x, size.y);
    if error return false, error;
    half := size / 2;
    corners := Vector3.[center + Vector3.{-half.x, 0, -half.y}, center + Vector3.{-half.x, 0, half.y},
                        center + Vector3.{half.x, 0, half.y}, center + Vector3.{half.x, 0, -half.y}];
    triangles: [QUAD_CORNERS.count] Vector3;
    for * triangles it.* = corners[QUAD_CORNERS[it_index]];
    error = append_triangles_3d(triangles, color);
    return !error, error;
}

draw_ray :: (ray: Ray, color: Color) -> bool, string {
    from, direction := ray.position, ray.direction;
    error := shape_3d_error("draw_ray", color, from.x, from.y, from.z, direction.x, direction.y, direction.z);
    if !error error = append_lines_3d(.[from, from + direction * RAY_LENGTH], color);
    return !error, error;
}

draw_grid :: (slices: s64, spacing: float32) -> bool, string {
    error := shape_3d_error("draw_grid", GRID_COLOR, spacing);
    if !error error = parts_error(slices);
    if error return false, error;
    scratch();
    half := max(slices, 0) / 2;
    reach := half * spacing;
    error = positions_error(.[.{-reach, 0, -reach}, .{-reach, 0, reach}, .{reach, 0, -reach}, .{reach, 0, reach}]);
    if error return false, error;
    append_lines_3d(grid_lines(-half, -1, spacing, reach), GRID_COLOR);
    append_lines_3d(grid_lines(0, 0, spacing, reach), GRID_MIDDLE_COLOR);
    append_lines_3d(grid_lines(1, half, spacing, reach), GRID_COLOR);
    return true, "";
}

#scope_file

#import "Basic";
#import "mrknlib/angles";

Math :: #import "Math";

SPHERE_RINGS :: 16;
SPHERE_SLICES :: 16;
CIRCLE_SIDES :: 36;
FEWEST_SIDES :: 3;
RAY_LENGTH :: 10000;
MOST_PARTS :: 65536;
GRID_COLOR :: Color.{191, 191, 191, 255};
GRID_MIDDLE_COLOR :: Color.{127, 127, 127, 255};

POINT :: Vector3.{0, 0, 0.1};
RIGHT :: Vector3.{1, 0, 0};
LEFT :: Vector3.{-1, 0, 0};
UP :: Vector3.{0, 1, 0};
TOWARD_VIEWER :: Vector3.{0, 0, 1};

QUAD_CORNERS :: int.[0, 1, 2, 0, 2, 3];
CUBE_EDGES :: int.[4, 5, 5, 7, 7, 6, 6, 4, 0, 1, 1, 3, 3, 2, 2, 0, 6, 2, 7, 3, 4, 0, 5, 1];
CUBE_FACES :: [4] int.[.[4, 5, 7, 6], .[1, 0, 2, 3], .[6, 7, 3, 2], .[0, 1, 5, 4], .[5, 1, 3, 7], .[0, 4, 6, 2]];

Rim :: struct {
    center: [3] float64;
    radius: float64;
    diagonals_below: Diagonals;
}

Diagonals :: enum { NONE; TO_THE_NEXT; FROM_THE_NEXT; }

scratch :: () #expand {
    mark := get_temporary_storage_mark();
    `defer set_temporary_storage_mark(mark);
}

corner_list :: (most: s64) -> [..] Vector3 {
    corners: [..] Vector3;
    corners.allocator = temp;
    array_reserve(*corners, most);
    return corners;
}

shape_3d_error :: ($call: string, color: Color, numbers: ..float32) -> string {
    error := draw_3d_error(call, color);
    if error return error;
    for numbers if !Math.is_finite(it) return "The positions, sizes and angles of a 3D shape must be finite.";
    return "";
}

parts_error :: (rings: s64, slices: s64 = 1) -> string {
    if rings > MOST_PARTS || slices > MOST_PARTS || (rings > 0 && slices > 0 && rings * slices > MOST_PARTS) {
        return #run tprint("A 3D shape can have at most % sides, or rings times slices.", MOST_PARTS);
    }
    return "";
}

positions_error :: (positions: [] Vector3) -> error: string {
    for positions {
        error := append_lines_3d(.[it, it], GRID_COLOR);
        if error return error;
    }
    return "";
}

is_inside_out :: (size: Vector3) -> bool {
    return cast(float64) size.x * size.y * size.z < 0;
}

cube_corners :: (position: Vector3, size: Vector3) -> [8] Vector3 {
    half := size / 2;
    corners: [8] Vector3;
    for * corners {
        it.* = position + Vector3.{ifx it_index & 1 then half.x else -half.x, ifx it_index & 2 then half.y else -half.y,
                                   ifx it_index & 4 then half.z else -half.z};
    }
    return corners;
}

grid_lines :: (first: s64, last: s64, spacing: float32, reach: float32) -> [] Vector3 {
    points := corner_list(4 * (last - first + 1));
    for first..last {
        aside := it * spacing;
        array_add(*points, .{aside, 0, -reach}, .{aside, 0, reach});
        array_add(*points, .{-reach, 0, aside}, .{reach, 0, aside});
    }
    return points;
}

sphere_rims :: (center: Vector3, radius: float32, rings: s64) -> [] Rim {
    rims := NewArray(rings + 1, Rim, allocator = temp);
    for * rims {
        cosine, sine := turn(180.0 * it_index / rings);
        it.* = .{.[center.x, center.y + cosine * radius, center.z], sine * radius, .TO_THE_NEXT};
    }
    return rims;
}

standing_ends :: (position: Vector3, height: float32, radius_top: float32, radius_bottom: float32) -> top: Rim, bottom: Rim {
    top := Rim.{.[position.x, cast(float64) position.y + height, position.z], radius_top, .NONE};
    return top, .{.[position.x, position.y, position.z], radius_bottom, .NONE};
}

axes_between :: (start: Vector3, end: Vector3) -> direction: Vector3, first_axis: Vector3, second_axis: Vector3 {
    offset := float64.[cast(float64) end.x - start.x, cast(float64) end.y - start.y, cast(float64) end.z - start.z];
    length := Math.sqrt(offset[0] * offset[0] + offset[1] * offset[1] + offset[2] * offset[2]);
    direction := UP;
    if length > 0 for offset direction.component[it_index] = xx (it / length);
    side := normalize(perpendicular(direction));
    return direction, normalize(cross(side, direction)), -side;
}

capsule_rims :: (start: Vector3, end: Vector3, radius: float32, rings: s64) -> [] Rim, first_axis: Vector3, second_axis: Vector3 {
    direction, first_axis, second_axis := axes_between(start, end);
    rims: [..] Rim;
    rims.allocator = temp;
    add_rim :: (center: Vector3, ring: s64, side: float64, diagonals: Diagonals) #expand {
        cosine, sine := turn(90.0 * ring / rings);
        rim := Rim.{radius = cosine * radius, diagonals_below = diagonals};
        for * rim.center it.* = center.component[it_index] + side * sine * radius * direction.component[it_index];
        array_add(*rims, rim);
    }
    for < 0..rings add_rim(end, it, 1, .FROM_THE_NEXT);
    first_of_start := ifx start == end then 1 else 0;
    for first_of_start..rings add_rim(start, it, -1, .TO_THE_NEXT);
    return rims, first_axis, second_axis;
}

append_cylinder :: (top: Rim, bottom: Rim, sides: s64, first_axis: Vector3, second_axis: Vector3, color: Color) -> error: string {
    rims := Rim.[top, top, bottom, bottom];
    rims[0].radius = 0;
    rims[1].radius = max(top.radius, 0.0);
    rims[2].radius = max(bottom.radius, 0.0);
    rims[3].radius = 0;
    return append_solid(rims, max(sides, FEWEST_SIDES), first_axis, second_axis, color);
}

append_solid :: (rims: [] Rim, sides: s64, first_axis: Vector3, second_axis: Vector3, color: Color) -> error: string {
    points := rim_points(rims, sides, first_axis, second_axis);
    triangles := corner_list(QUAD_CORNERS.count * (rims.count - 1) * sides);
    for lower: 1..rims.count - 1 for side: 0..sides - 1 {
        above := points.data + (lower - 1) * (sides + 1) + side;
        below := points.data + lower * (sides + 1) + side;
        if rims[lower - 1].radius > 0 array_add(*triangles, above[0], above[1], below[1]);
        if rims[lower].radius > 0     array_add(*triangles, above[0], below[1], below[0]);
    }
    return append_triangles_3d(triangles, color);
}

append_wires :: (rims: [] Rim, sides: s64, first_axis: Vector3, second_axis: Vector3, color: Color) -> error: string {
    points := rim_points(rims, sides, first_axis, second_axis);
    lines := corner_list(6 * rims.count * sides);
    for rim, upper: rims for side: 0..sides - 1 {
        above := points.data + upper * (sides + 1) + side;
        if rim.radius != 0 array_add(*lines, above[0], above[1]);
        if upper == rims.count - 1 continue;
        below := above + sides + 1;
        array_add(*lines, above[0], below[0]);
        if rim.radius == 0 || rims[upper + 1].radius == 0 continue;
        if rim.diagonals_below == .TO_THE_NEXT   array_add(*lines, above[0], below[1]);
        if rim.diagonals_below == .FROM_THE_NEXT array_add(*lines, above[1], below[0]);
    }
    return append_lines_3d(lines, color);
}

rim_points :: (rims: [] Rim, sides: s64, first_axis: Vector3, second_axis: Vector3) -> [] Vector3 {
    points := NewArray(rims.count * (sides + 1), Vector3, initialize = false, allocator = temp);
    for side: 0..sides {
        cosine, sine := turn(360.0 * side / sides);
        outward: [3] float64;
        for * outward it.* = cosine * first_axis.component[it_index] + sine * second_axis.component[it_index];
        for rim, index: rims {
            point := *points[index * (sides + 1) + side];
            for outward point.component[it_index] = xx (rim.center[it_index] + it * rim.radius);
        }
    }
    return points;
}
