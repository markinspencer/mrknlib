RayCollision :: struct {
    hit: bool;
    distance: float32;
    point: Vector3;
    normal: Vector3;
}

BoundingBox :: struct {
    min: Vector3;
    max: Vector3;
}

check_collision_spheres :: (center1: Vector3, radius1: float32, center2: Vector3, radius2: float32) -> bool {
    if !is_valid_sphere(center1, radius1) || !is_valid_sphere(center2, radius2) return false;
    return within_reach(center1, center2, cast(float64) radius1 + radius2);
}

check_collision_boxes :: (box1: BoundingBox, box2: BoundingBox) -> bool {
    if !is_valid(box1) || !is_valid(box2) return false;
    for axis: 0..2 {
        if box1.max.component[axis] < box2.min.component[axis] return false;
        if box2.max.component[axis] < box1.min.component[axis] return false;
    }
    return true;
}

check_collision_box_sphere :: (box: BoundingBox, center: Vector3, radius: float32) -> bool {
    if !is_valid(box) || !is_valid_sphere(center, radius) return false;
    nearest: Vector3;
    for * nearest.component it.* = clamp(center.component[it_index], box.min.component[it_index], box.max.component[it_index]);
    return within_reach(center, nearest, radius);
}

get_ray_collision_sphere :: (ray: Ray, center: Vector3, radius: float32) -> RayCollision {
    if !is_valid(ray) || !is_valid_sphere(center, radius) return .{};
    direction := widen(ray.direction);
    to_center := between(ray.position, center);
    along := dot(to_center, direction);
    across := cross(to_center, direction);
    length_squared := dot(direction, direction);
    radius_squared := cast(float64) radius * radius;
    room := radius_squared * length_squared - dot(across, across);
    starts_inside := dot(to_center, to_center) < radius_squared;
    if !starts_inside && (along < 0 || room < 0) return .{};

    half_chord := Math.sqrt(max(room, 0.0));
    if !starts_inside half_chord = -half_chord;
    from_center := (cross(across, direction) + direction * half_chord) * (1 / length_squared);
    outward := unit(from_center);
    return public(.{distance = max(along + half_chord, 0.0) / length_squared, point = widen(center) + from_center,
                    normal = ifx starts_inside then outward * -1 else outward});
}

get_ray_collision_box :: (ray: Ray, box: BoundingBox) -> RayCollision {
    if !is_valid(ray) || !is_valid(box) return .{};
    entry, exit := -Math.FLOAT64_INFINITY, Math.FLOAT64_INFINITY;
    for axis: 0..2 {
        near, far := sides_on_the_way(ray, box, axis);
        if ray.direction.component[axis] == 0 {
            if ray.position.component[axis] <= near || ray.position.component[axis] >= far return .{};
            continue;
        }
        entry = max(entry, distance_to(ray, axis, near));
        exit = min(exit, distance_to(ray, axis, far));
    }
    if entry > exit || exit <= 0 && entry < 0 return .{};

    starts_inside := entry < 0;
    distance := ifx starts_inside then exit else entry;
    point, normal: Offset;
    for axis: 0..2 {
        near, far := sides_on_the_way(ray, box, axis);
        side := ifx starts_inside then far else near;
        direction: float64 = ray.direction.component[axis];
        if distance_to(ray, axis, side) == distance {
            point.component[axis] = side;
            normal.component[axis] = ifx direction > 0 then -1 else 1;
        } else {
            point.component[axis] = clamp(ray.position.component[axis] + direction * distance, xx min(near, far), xx max(near, far));
        }
    }
    return public(.{distance, point, unit(normal)});
}

get_ray_collision_triangle :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3) -> RayCollision {
    return public(triangle_contact(ray, p1, p2, p3));
}

get_ray_collision_quad :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3) -> RayCollision {
    for Vector3.[p1, p2, p3, p4] if !is_finite(it) return .{};
    return public(nearer(ray, triangle_contact(ray, p1, p2, p4), triangle_contact(ray, p2, p3, p4)));
}

get_ray_collision_mesh :: (ray: Ray, mesh: Mesh, transform: Matrix) -> RayCollision {
    if is_unloaded(mesh) return .{};
    points := points_of(mesh);
    corners := ifx mesh.indices.count then mesh.indices.count else points.count;
    nearest: Contact;
    for triangle: 0..min(mesh.triangle_count, corners / 3) - 1 {
        places: [3] Vector3;
        for * places {
            corner := 3 * triangle + it_index;
            if mesh.indices.count corner = mesh.indices[corner];
            if corner >= points.count continue triangle;
            it.* = vector3_transform(points[corner], transform);
        }
        nearest = nearer(ray, nearest, triangle_contact(ray, places[0], places[1], places[2]));
    }
    return public(nearest);
}

get_mesh_bounding_box :: (mesh: Mesh) -> BoundingBox {
    if is_unloaded(mesh) return .{};
    points := points_of(mesh);
    if !points.count return .{};
    box := BoundingBox.{points[0], points[0]};
    for points box = .{min_components(box.min, it), max_components(box.max, it)};
    return box;
}

#scope_file

#import "Basic";
Math :: #import "Math";

NEAREST_TRIANGLE_HIT_INVERTED :: 1000000;

Offset :: struct {
    x, y, z: float64;
    #overlay(x) component: [3] float64;
}

Contact :: struct {
    distance: float64 = Math.FLOAT64_INFINITY;
    point: Offset;
    normal: Offset;
}

public :: (contact: Contact) -> RayCollision {
    collision := RayCollision.{true, cast(float32) contact.distance, narrow(contact.point), narrow(contact.normal)};
    if !Math.is_finite(collision.distance) || !is_finite(collision.point) return .{};
    return collision;
}

nearer :: (ray: Ray, first: Contact, second: Contact) -> Contact {
    if !Math.is_finite(first.distance) return second;
    if !Math.is_finite(second.distance) return first;
    return ifx dot(second.point - first.point, widen(ray.direction)) < 0 then second else first;
}

points_of :: (mesh: Mesh) -> [] Vector3 {
    return .{clamp(mesh.vertex_count, 0, mesh.vertices.count / 3), cast(*Vector3) mesh.vertices.data};
}

triangle_contact :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3) -> Contact {
    if !is_valid(ray) || !is_finite(p1) || !is_finite(p2) || !is_finite(p3) return .{};
    corner1, corner2, corner3 := seen_along(ray, p1), seen_along(ray, p2), seen_along(ray, p3);
    share1, share2, share3 := cross(corner2, corner3), cross(corner3, corner1), cross(corner1, corner2);
    if min(share1, share2, share3) < 0 && max(share1, share2, share3) > 0 return .{};
    whole := share1 + share2 + share3;
    normal := cross(between(p1, p2), between(p1, p3));
    if whole == 0 || dot(normal, normal) == 0 || starts_at_plane(ray, p1, normal) return .{};

    share1 /= whole;
    share2 /= whole;
    share3 /= whole;
    distance := share1 * corner1.distance + share2 * corner2.distance + share3 * corner3.distance;
    if distance <= 0 return .{};
    return .{distance, widen(p1) * share1 + widen(p2) * share2 + widen(p3) * share3, unit(normal)};
}

starts_at_plane :: (ray: Ray, on_plane: Vector3, normal: Offset) -> bool {
    height, approach := dot(normal, between(ray.position, on_plane)), dot(normal, widen(ray.direction));
    if approach < 0 height, approach = -height, -approach;
    return approach == 0 || height * NEAREST_TRIANGLE_HIT_INVERTED <= approach;
}

Seen_Corner :: struct {
    x, y: float64;
    distance: float64;
}

seen_along :: (ray: Ray, corner: Vector3) -> Seen_Corner {
    toward, direction := between(ray.position, corner), widen(ray.direction);
    x, y, z := Math.abs(direction.x), Math.abs(direction.y), Math.abs(direction.z);
    if x >= y && x >= z return .{toward.y * direction.x - toward.x * direction.y, toward.z * direction.x - toward.x * direction.z, toward.x / direction.x};
    if y >= z           return .{toward.z * direction.y - toward.y * direction.z, toward.x * direction.y - toward.y * direction.x, toward.y / direction.y};
    return                     .{toward.x * direction.z - toward.z * direction.x, toward.y * direction.z - toward.z * direction.y, toward.z / direction.z};
}

sides_on_the_way :: (ray: Ray, box: BoundingBox, axis: int) -> near: float32, far: float32 {
    low, high := box.min.component[axis], box.max.component[axis];
    if ray.direction.component[axis] < 0 return high, low;
    return low, high;
}

distance_to :: (ray: Ray, axis: int, side: float32) -> float64 {
    return (cast(float64) side - ray.position.component[axis]) / ray.direction.component[axis];
}

cross :: (a: Seen_Corner, b: Seen_Corner) -> float64 {
    return a.x * b.y - a.y * b.x;
}

operator + :: (a: Offset, b: Offset) -> Offset { return .{a.x + b.x, a.y + b.y, a.z + b.z}; }
operator - :: (a: Offset, b: Offset) -> Offset { return .{a.x - b.x, a.y - b.y, a.z - b.z}; }
operator * :: (v: Offset, scalar: float64) -> Offset { return .{v.x * scalar, v.y * scalar, v.z * scalar}; }

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

is_valid :: (ray: Ray) -> bool {
    return is_finite(ray.position) && is_finite(ray.direction) && ray.direction != Vector3.{0, 0, 0};
}

is_valid :: (box: BoundingBox) -> bool {
    return is_finite(box.min) && is_finite(box.max) &&
        box.min.x <= box.max.x && box.min.y <= box.max.y && box.min.z <= box.max.z;
}

is_valid_sphere :: (center: Vector3, radius: float32) -> bool {
    return is_finite(center) && Math.is_finite(radius) && radius >= 0;
}

within_reach :: (from: Vector3, to: Vector3, reach: float64) -> bool {
    limit := cast(float32) reach * cast(float32) reach;
    if limit < Math.FLOAT32_MIN || limit > Math.FLOAT32_MAX {
        exact := between(from, to);
        return dot(exact, exact) <= reach * reach;
    }
    return Math.length_squared(to - from) <= limit;
}

widen :: (v: Vector3) -> Offset {
    return .{v.x, v.y, v.z};
}

narrow :: (v: Offset) -> Vector3 {
    return .{cast(float32) v.x, cast(float32) v.y, cast(float32) v.z};
}

between :: (from: Vector3, to: Vector3) -> Offset {
    return widen(to) - widen(from);
}

dot :: (a: Offset, b: Offset) -> float64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

cross :: (a: Offset, b: Offset) -> Offset {
    return .{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

unit :: (v: Offset) -> Offset {
    length := Math.sqrt(dot(v, v));
    return ifx length > 0 then v * (1 / length) else .{};
}
