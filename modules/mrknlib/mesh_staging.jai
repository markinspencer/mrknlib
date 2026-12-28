#scope_module

STAGE_MESHES :: #run use_mesh_staging();

use_mesh_staging :: () -> bool {
    Compiler :: #import "Compiler";
    stage := true;
    for arg: Compiler.get_build_options().compile_time_command_line {
        if arg == "force_mesh_staging" return true;
        if arg == "host_mesh_storage" stage = false;
    }
    return stage;
}

MESH_STAGE_BYTES :: 16 * 1024 * 1024;

SEPARATE_ARRAYS :: renderer_types.MeshBuffer.[.NORMAL, .COLOR, .TANGENT, .TEXCOORD2, .BONEINDICES, .BONEWEIGHTS];

stored_bytes :: (buffer: renderer_types.MeshBuffer, bytes: s64) -> s64 {
    return ifx buffer == .BONEINDICES then bytes * size_of(float32) else bytes;
}

put_array :: (place: *u8, buffer: renderer_types.MeshBuffer, data: [] u8) {
    if buffer != .BONEINDICES {
        memcpy(place, data.data, data.count);
        return;
    }
    numbers := cast(*float32) place;
    for data numbers[it_index] = xx it;
}

stage_mesh :: (mesh: *Mesh_Buffer, arrays: Mesh_Arrays, vertices: [] [8] float32 = .{}) -> u64, string {
    using renderer_types.MeshBuffer;
    stride := ifx mesh.facts.lit then LIT_MESH_VERTEX_BYTES else MESH_VERTEX_BYTES;
    first: s64;
    while first < mesh.facts.vertex_count {
        place, amount, error := mesh_range(mesh, first * stride, mesh.facts.vertex_count - first, stride);
        if error return 0, shutdown_after_error(error);
        if mesh.facts.lit copy_lit_vertices(place, .{amount, vertices.data + first});
        else interleave_vertices(place, arrays, amount, first);
        first += amount;
    }
    for SEPARATE_ARRAYS {
        error := stage_array(mesh, it, arrays[it]);
        if error return 0, shutdown_after_error(error);
    }
    error := stage_array(mesh, .INDICES, arrays[INDICES]);
    if error return 0, shutdown_after_error(error);
    return number_mesh(mesh), "";
}

stage_array :: (mesh: *Mesh_Buffer, buffer: renderer_types.MeshBuffer, data: [] u8) -> string {
    if !data.count return "";
    step: s64 = ifx buffer == .BONEINDICES then 1 else 4;
    first: s64;
    while first < data.count {
        offset := mesh.offsets[buffer] + stored_bytes(buffer, first);
        place, amount, error := mesh_range(mesh, offset, (data.count - first) / step, 4);
        if error return error;
        put_array(place, buffer, .{amount * step, data.data + first});
        first += amount * step;
    }
    return "";
}

#scope_file

#import "Basic";
renderer_types :: #import "mrknlib/renderer_types";
