Mesh :: struct {
    vertex_count: s64;
    triangle_count: s64;
    vertices: [] float32;
    texcoords: [] float32;
    texcoords2: [] float32;
    normals: [] float32;
    tangents: [] float32;
    colors: [] u8;
    indices: [] u32;
    bone_count: s64;
    bone_indices: [] u8;
    bone_weights: [] float32;
    anim_vertices: [] float32;
    anim_normals: [] float32;
    id: u64;
}

MeshBuffer :: renderer_types.MeshBuffer;

upload_mesh :: (mesh: *Mesh, dynamic: bool) -> bool, string {
    error := upload(mesh, dynamic);
    return !error, error;
}

update_mesh_buffer :: (mesh: Mesh, index: MeshBuffer, data: [] $T, offset: int) -> bool, string {
    #assert size_of(T) > 0;
    KIND :: #run kind_of(type_info(T));
    error := change_buffer(mesh.id, index, KIND, .{data.count * size_of(T), xx data.data}, offset);
    return !error, error;
}

unload_mesh :: (mesh: Mesh) -> bool, string {
    if window.handle != null && release_mesh(mesh.id) return true, "";
    return false, "Provide an uploaded mesh to unload_mesh(). This one was never uploaded or is already unloaded.";
}

#scope_module

ALREADY_UPLOADED :: "This mesh already has an id from an earlier upload_mesh(). Change it with update_mesh_buffer().";

MESH_UNLOADED :: "This mesh is already unloaded.";

is_unloaded :: (mesh: Mesh) -> bool {
    return mesh.id && !ownership.is_live(mesh.id, .MESH);
}

error_of_arrays :: (mesh: Mesh) -> string {
    _, error := facts_of(mesh, arrays_of(mesh));
    return error;
}

adopt_mesh :: (mesh: *Mesh, dynamic := false) -> error: string {
    if mesh.id return ALREADY_UPLOADED;
    error := upload(mesh, dynamic);
    if error free_arrays(mesh);
    else for memory_of(mesh.*) ownership.keep(mesh.id, it);
    return error;
}

free_arrays :: (mesh: *Mesh) {
    for memory_of(mesh.*) if it free(it, context.default_allocator);
    mesh.* = .{};
}

release_mesh :: (id: u64) -> bool {
    known := ownership.release(id, .MESH);
    live := backend.mesh_facts(id) && backend.release_mesh(id);
    return known || live;
}

#scope_file

Value_Kind :: enum u8 {
    OTHER;
    FLOAT32;
    BYTE;
    INDEX;
}

Array_Rule :: struct {
    name: string;
    buffer: MeshBuffer;
    values: s64;
    kind: Value_Kind;
}

ARRAYS :: Array_Rule.[
    .{"vertices", .POSITION, 3, .FLOAT32},
    .{"texcoords", .TEXCOORD, 2, .FLOAT32},
    .{"normals", .NORMAL, 3, .FLOAT32},
    .{"colors", .COLOR, 4, .BYTE},
    .{"tangents", .TANGENT, 4, .FLOAT32},
    .{"texcoords2", .TEXCOORD2, 2, .FLOAT32},
    .{"indices", .INDICES, 1, .INDEX},
    .{"bone_indices", .BONEINDICES, 4, .BYTE},
    .{"bone_weights", .BONEWEIGHTS, 4, .FLOAT32},
];
#assert ARRAYS.count == renderer_types.MESH_BUFFERS;

MOST_VERTICES :: 0x1000000;
MOST_BYTES :: 0x40000000;

bytes_of :: (values: [] $T) -> [] u8 {
    return .{values.count * size_of(T), xx values.data};
}

memory_of :: (mesh: Mesh) -> [11] *void {
    return .[mesh.vertices.data, mesh.texcoords.data, mesh.texcoords2.data, mesh.normals.data, mesh.tangents.data,
             mesh.colors.data, mesh.indices.data, mesh.bone_indices.data, mesh.bone_weights.data,
             mesh.anim_vertices.data, mesh.anim_normals.data];
}

arrays_of :: (mesh: Mesh) -> backend.Mesh_Arrays {
    arrays: backend.Mesh_Arrays;
    using MeshBuffer;
    arrays[POSITION] = bytes_of(mesh.vertices);
    arrays[TEXCOORD] = bytes_of(mesh.texcoords);
    arrays[NORMAL] = bytes_of(mesh.normals);
    arrays[COLOR] = mesh.colors;
    arrays[TANGENT] = bytes_of(mesh.tangents);
    arrays[TEXCOORD2] = bytes_of(mesh.texcoords2);
    arrays[INDICES] = bytes_of(mesh.indices);
    arrays[BONEINDICES] = mesh.bone_indices;
    arrays[BONEWEIGHTS] = bytes_of(mesh.bone_weights);
    return arrays;
}

upload :: (mesh: *Mesh, dynamic: bool) -> error: string {
    if window.handle == null return "Call init_window() before upload_mesh().";
    if mesh.id return ALREADY_UPLOADED;
    arrays := arrays_of(mesh.*);
    if !mesh.normals.count arrays[MeshBuffer.NORMAL] = bytes_of(mesh.anim_normals);
    facts, error := facts_of(mesh.*, arrays);
    if error return error;

    facts.dynamic = dynamic || mesh.anim_vertices.count || (mesh.bone_indices.count && mesh.bone_weights.count);
    numbered: [] u32;
    defer free(numbered.data, context.default_allocator);
    if !facts.indexed {
        numbered = NewArray(mesh.vertex_count, u32, initialize = false, allocator = context.default_allocator);
        for * numbered it.* = xx it_index;
        arrays[MeshBuffer.INDICES] = bytes_of(numbered);
    }
    if mesh.anim_vertices.count arrays[MeshBuffer.POSITION] = bytes_of(mesh.anim_vertices);
    if mesh.anim_normals.count arrays[MeshBuffer.NORMAL] = bytes_of(mesh.anim_normals);

    width, height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id:, error = backend.create_mesh(window.handle, width, height, arrays, facts);
    if error return error;
    ownership.own(id, .MESH);
    mesh.id = id;
    return "";
}

facts_of :: (mesh: Mesh, arrays: backend.Mesh_Arrays) -> backend.Mesh_Facts, error: string {
    facts: backend.Mesh_Facts;
    if mesh.vertex_count < 1 || mesh.vertex_count > MOST_VERTICES return facts, "Mesh.vertex_count must be between 1 and 16,777,216.";
    if mesh.triangle_count < 1 return facts, "Mesh.triangle_count must be at least 1.";
    for moved: ([] float32).[mesh.anim_vertices, mesh.anim_normals] {
        if moved.count && (moved.count != 3 * mesh.vertex_count || !moved.data) {
            return facts, "Mesh.anim_vertices and Mesh.anim_normals need 3 numbers for each vertex of Mesh.vertex_count.";
        }
    }
    facts.vertex_count = mesh.vertex_count;
    facts.indexed = mesh.indices.count != 0;
    total := mesh.vertex_count * backend.MESH_VERTEX_BYTES;
    for rule: ARRAYS {
        bytes := arrays[rule.buffer];
        items := ifx rule.buffer == .INDICES then 3 * mesh.triangle_count else mesh.vertex_count;
        needed := items * rule.values * value_bytes(rule.kind);
        if !bytes.count && rule.buffer != .POSITION continue;
        if bytes.count != needed || !bytes.data {
            if rule.buffer == .INDICES return facts, "Mesh.indices needs three numbers for each triangle of Mesh.triangle_count.";
            return facts, tprint("Mesh.% needs % numbers for each vertex of Mesh.vertex_count.", rule.name, rule.values);
        }
        facts.array_bytes[rule.buffer] = bytes.count;
        if rule.buffer != .POSITION && rule.buffer != .TEXCOORD total += bytes.count;
    }
    if !facts.indexed {
        if mesh.vertex_count != 3 * mesh.triangle_count {
            return facts, "A mesh without indices needs three vertices for each triangle of Mesh.triangle_count.";
        }
        total += mesh.vertex_count * size_of(u32);
    }
    if total > MOST_BYTES return facts, "The arrays of a mesh cannot exceed 1 GiB.";
    facts.index_count = ifx facts.indexed then mesh.indices.count else mesh.vertex_count;

    error := include_values(*facts, .POSITION, bytes_of(ifx mesh.anim_vertices.count then mesh.anim_vertices else mesh.vertices), 0);
    if !error error = include_values(*facts, .TEXCOORD, arrays[MeshBuffer.TEXCOORD], 0);
    if !error error = include_values(*facts, .COLOR, arrays[MeshBuffer.COLOR], 0);
    if !error error = include_values(*facts, .INDICES, arrays[MeshBuffer.INDICES], 0);
    return facts, error;
}

INVALID_COORDINATES :: "Mesh positions and texture coordinates must be finite.";

extend_bound :: inline (bound: *float32, value: float32) -> bool {
    if !Math.is_finite(value) return false;
    bound.* = max(bound.*, Math.abs(value));
    return true;
}

include_values :: (facts: *backend.Mesh_Facts, buffer: MeshBuffer, bytes: [] u8, first_value: s64) -> error: string {
    if buffer == {
        case .POSITION;
            if first_value % 3 == 0 && bytes.count % size_of([3] float32) == 0 {
                for point: array_of([3] float32, bytes) {
                    for value, axis: point if !extend_bound(*facts.bounds[axis], value) return INVALID_COORDINATES;
                }
            } else {
                for value: array_of(float32, bytes) {
                    axis := (first_value + it_index) % 3;
                    if !extend_bound(*facts.bounds[axis], value) return INVALID_COORDINATES;
                }
            }
        case .TEXCOORD;
            finite := true;
            repeats := false;
            for array_of(float32, bytes) {
                finite &= Math.is_finite(it);
                repeats |= shows_outside(it);
            }
            if !finite return INVALID_COORDINATES;
            facts.repeats |= repeats;
        case .COLOR;
            if bytes.count facts.colored = true;
            for bytes if (first_value + it_index) % 4 == 3 && it != 255 facts.transparent = true;
        case .INDICES;
            largest: u32;
            for array_of(u32, bytes) largest = max(largest, it);
            if largest >= facts.vertex_count return "A mesh index points past the last vertex.";
    }
    return "";
}

array_of :: ($T: Type, bytes: [] u8) -> [] T {
    return .{bytes.count / size_of(T), xx bytes.data};
}

value_bytes :: (kind: Value_Kind) -> s64 {
    return ifx kind == .BYTE then 1 else 4;
}

change_buffer :: (id: u64, buffer: MeshBuffer, kind: Value_Kind, bytes: [] u8, offset: s64) -> error: string {
    current := ifx window.handle != null then backend.mesh_facts(id);
    if !current || current.lit return "Provide an uploaded mesh to update_mesh_buffer().";
    if buffer < .POSITION || buffer > .BONEWEIGHTS return "Choose one of the MeshBuffer values.";
    size := current.array_bytes[buffer];
    if !size return "This mesh was uploaded without such an array.";
    rule := ARRAYS[buffer];
    if kind != rule.kind {
        if rule.kind == .INDEX return "The indices of a mesh are u32 values.";
        return ifx rule.kind == .BYTE then "Colors and bone numbers of a mesh are u8 values." else "This array of a mesh holds float32 values.";
    }
    if offset < 0 || offset > size || bytes.count < 0 || bytes.count > size - offset return "The new values must lie inside the array of the mesh.";
    if offset % value_bytes(kind) return "The offset counts bytes and must not cut a value in half.";
    if !bytes.count return "";
    if !bytes.data return "Provide the new values.";

    facts := current.*;
    error := include_values(*facts, buffer, bytes, offset / value_bytes(kind));
    if !error error = backend.update_mesh(id, buffer, offset, bytes, facts);
    return error;
}

kind_of :: (info: *Type_Info) -> Value_Kind {
    if info.type == {
        case .FLOAT;
            return ifx info.runtime_size == 4 then .FLOAT32 else .OTHER;
        case .INTEGER;
            integer := cast(*Type_Info_Integer) info;
            if integer.signed return .OTHER;
            return ifx info.runtime_size == 1 then .BYTE else ifx info.runtime_size == 4 then .INDEX else .OTHER;
        case .ARRAY;
            array := cast(*Type_Info_Array) info;
            return ifx array.array_type == .FIXED then kind_of(array.element_type) else .OTHER;
        case .STRUCT;
            kind := Value_Kind.OTHER;
            for * (cast(*Type_Info_Struct) info).members {
                if it.flags & .CONSTANT continue;
                member := kind_of(it.type);
                if member == .OTHER || (kind != .OTHER && member != kind) return .OTHER;
                kind = member;
            }
            return kind;
    }
    return .OTHER;
}

ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";
#import "Basic";
Math :: #import "Math";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
