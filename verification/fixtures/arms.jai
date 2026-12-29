Arm :: struct {
    name: string;
    from, to: Vector3;
    color: Color;
}

ARMS :: Arm.[
    .{"red",   .{0, 0, 0}, .{6, 1, 1}, .{204, 51, 51, 255}},
    .{"green", .{0, 1, 0}, .{1, 4, 1}, .{51, 204, 102, 255}},
    .{"blue",  .{0, 0, 1}, .{1, 1, 3}, .{51, 102, 204, 255}}
];

CORNERS_OF_AN_ARM :: 36;
PAINT :: Color.{150, 60, 210, 255};

Named_Picture :: struct {
    name: string;
    color: Color;
    file: string;
    type := "png";
}

NAMED_PICTURES :: Named_Picture.[
    .{name = "inside",     color = .{250, 120, 10, 255}},
    .{name = "inside.tga", color = .{10, 245, 25, 255}, type = "tga"},
    .{name = "beside",     color = .{30, 40, 200, 255}, file = "beside.png"},
    .{name = "beside.tga", color = .{90, 200, 210, 255}, file = "beside.tga", type = "tga"},
    .{name = "plain",      color = .{220, 20, 160, 255}, file = "plain"},
    .{name = "gone",       color = BLANK},
    .{name = "../paint",   color = BLANK},
];

write_arms :: (folder: string) {
    write_file(tprint("%/arms.obj", folder), arms_as_obj(folder));
    write_file(tprint("%/arms.GLB", folder), arms_as_glb());
    write_file(tprint("%/arms.iqm", folder), arms_as_iqm(folder));
    write_file(tprint("%/arms.vox", folder), arms_as_vox());
    write_file(tprint("%/arms.m3d", folder), arms_as_m3d());
    write_file(tprint("%/painted.m3d", folder), arms_as_m3d(painted = true));
    write_file(tprint("%/broken.png", folder), "This is not a picture.");
    write_file(tprint("%/paint.png", folder), picture_of(PAINT, "png"));
    write_file(tprint("%/pictured.m3d", folder), pictures_as_m3d());
    for NAMED_PICTURES if it.file write_file(tprint("%/%", folder, it.file), picture_of(it.color, it.type));
}

#scope_file

write_file :: (name: string, text: string) {
    check(File.write_entire_file(name, text), name);
}

picture_of :: (color: Color, type: string) -> string {
    image := gen_image_color(1, 1, color);
    defer unload_image(image);
    bytes, error := export_image_to_memory(image, type);
    check(!error, error);
    defer array_free(bytes);
    return copy_string(cast(string) bytes,, temp);
}

corners_of :: (arm: Arm) -> [CORNERS_OF_AN_ARM] Vector3 {
    SIDES :: [4] s64.[
        .[4, 5, 7, 6], .[1, 0, 2, 3],
        .[1, 3, 7, 5], .[0, 4, 6, 2],
        .[2, 6, 7, 3], .[0, 1, 5, 4]
    ];
    ends := Vector3.[arm.from, arm.to];
    corners: [CORNERS_OF_AN_ARM] Vector3;
    for side, side_index: SIDES for s64.[0, 1, 2, 0, 2, 3] {
        number := side[it];
        corners[it_index + 6 * side_index] = .{ends[number & 1].x, ends[(number >> 1) & 1].y, ends[number >> 2].z};
    }
    return corners;
}

bytes_of :: (values: [] $T) -> string {
    return .{values.count * size_of(T), xx values.data};
}

arms_as_obj :: (folder: string) -> string {
    library, text: String_Builder;
    library.allocator = temp;
    text.allocator = temp;
    append(*text, "mtllib arms.mtl\n");
    for arm: ARMS {
        print_to_builder(*library, "newmtl %\nKd % % %\n", arm.name, arm.color.r / 255.0, arm.color.g / 255.0, arm.color.b / 255.0);
        print_to_builder(*text, "o %\nusemtl %\n", arm.name, arm.name);
        for corners_of(arm) print_to_builder(*text, "v % % %\n%", it.x, it.y, it.z, ifx it_index % 3 == 2 then "f -3 -2 -1\n" else "");
    }
    write_file(tprint("%/arms.mtl", folder), builder_to_string(*library,, temp));
    return builder_to_string(*text,, temp);
}

arms_as_glb :: () -> string {
    ARM_BYTES :: CORNERS_OF_AN_ARM * size_of(Vector3);
    TURN_BYTES :: size_of([2] Quaternion);
    TIMES :: #run ARM_BYTES * ARMS.count;
    TURNS :: #run TIMES + size_of([2] float32);
    BUFFER :: #run TURNS + 3 * TURN_BYTES;
    materials, views, accessors, parts, animations, binary, file: String_Builder;
    for *String_Builder.[*materials, *views, *accessors, *parts, *animations, *binary, *file] it.*.allocator = temp;
    for ARMS {
        comma := ifx it_index then "," else "";
        print_to_builder(*materials, "%0{'pbrMetallicRoughness':{'baseColorFactor':[%0,%0,%0,1]}}", comma, it.color.r / 255.0, it.color.g / 255.0, it.color.b / 255.0);
        print_to_builder(*views, "%0{'buffer':0,'byteOffset':%0,'byteLength':%0}", comma, it_index * ARM_BYTES, ARM_BYTES);
        print_to_builder(*accessors, "%0{'bufferView':%0,'componentType':5126,'count':%0,'type':'VEC3'}", comma, it_index, CORNERS_OF_AN_ARM);
        print_to_builder(*parts, "%0{'attributes':{'POSITION':%0},'material':%0}", comma, it_index, it_index);
        corners := corners_of(it);
        append(*binary, bytes_of(corners));
    }

    print_to_builder(*views, ",{'buffer':0,'byteOffset':%0,'byteLength':%0}", TIMES, BUFFER - TIMES);
    print_to_builder(*accessors, ",{'bufferView':%0,'componentType':5126,'count':2,'type':'SCALAR'}", ARMS.count);
    append(*binary, bytes_of(float32.[0, 1]));
    for string.["x", "y", "z"] {
        comma := ifx it_index then "," else "";
        print_to_builder(*accessors, ",{'bufferView':%0,'byteOffset':%0,'componentType':5126,'count':2,'type':'VEC4'}", ARMS.count, TURNS - TIMES + it_index * TURN_BYTES);
        print_to_builder(*animations, "%0{'name':'%0','samplers':[{'input':%0,'output':%0}],'channels':[{'sampler':0,'target':{'node':0,'path':'rotation'}}]}",
            comma, it, ARMS.count, ARMS.count + 1 + it_index);
        turns := Quaternion.[.{0, 0, 0, 1}, .{0, 0, 0, 0.70710677}];
        turns[1].component[it_index] = turns[1].w;
        append(*binary, bytes_of(turns));
    }
    text := tprint("{'asset':{'version':'2.0'},'buffers':[{'byteLength':%0}],'bufferViews':[%0],'accessors':[%0],'materials':[%0],'meshes':[{'primitives':[%0]}],'nodes':[{'mesh':0}],'animations':[%0]}",
        BUFFER, builder_to_string(*views,, temp), builder_to_string(*accessors,, temp), builder_to_string(*materials,, temp), builder_to_string(*parts,, temp), builder_to_string(*animations,, temp));
    for * cast([] u8) text if it.* == #char "'" it.* = #char "\"";
    while text.count % 4 text = tprint("% ", text);
    append(*file, bytes_of(u32.[0x46546c67, 2, xx (28 + text.count + BUFFER), xx text.count, 0x4e4f534a]));
    append(*file, text);
    append(*file, bytes_of(u32.[BUFFER, 0x004e4942]));
    append(*file, builder_to_string(*binary,, temp));
    return builder_to_string(*file,, temp);
}

arms_as_iqm :: (folder: string) -> string {
    NAMES :: "\0red\0green\0blue\0red.png\0green.png\0blue.png\0wave\0bone\0\0\0\0";
    #assert NAMES.count % 4 == 0;
    NO_PARENT :: 0xffff_ffff;
    HEADER_BYTES :: 124;
    TRIANGLES :: CORNERS_OF_AN_ARM / 3;
    name_at :: (name: string) -> u32 {
        return cast(u32) find_index_from_left(NAMES, tprint("\0%\0", name)) + 1;
    }

    header: [27] u32;
    body: String_Builder;
    body.allocator = temp;
    add :: (bytes: string) -> u32 #expand {
        offset := HEADER_BYTES + builder_string_length(*body);
        append(*body, bytes);
        return xx offset;
    }

    names := add(NAMES);
    corners: [..] Vector3;
    meshes: [..] u32;
    triangles: [..] u32;
    corners.allocator = temp;
    meshes.allocator = temp;
    triangles.allocator = temp;
    for ARMS {
        write_file(tprint("%/%.png", folder, it.name), picture_of(it.color, "png"));
        array_add(*meshes, name_at(it.name), name_at(tprint("%.png", it.name)), xx corners.count, CORNERS_OF_AN_ARM, xx (it_index * TRIANGLES), TRIANGLES);
        for corners_of(it) array_add(*corners, it);
    }
    for 0..corners.count - 1 array_add(*triangles, xx it);
    positions := add(bytes_of(corners));
    arrays := add(bytes_of(u32.[0, 0, 7, 3, positions]));
    mesh_list := add(bytes_of(meshes));
    triangle_list := add(bytes_of(triangles));
    bones := add(bytes_of(u32.[name_at("bone"), NO_PARENT]));
    still := float32.[0, 0, 0, 0, 0, 0, 1, 1, 1, 1];
    add(bytes_of(still));
    poses := add(bytes_of(u32.[NO_PARENT, 0]));
    add(bytes_of(still));
    add(bytes_of(still));
    animations := add(bytes_of(u32.[name_at("wave"), 0, 1, 0, 0]));

    size := HEADER_BYTES + builder_string_length(*body);
    header = .[2, xx size, 0, NAMES.count, names, ARMS.count, mesh_list, 1, xx corners.count, arrays,
               xx (triangles.count / 3), triangle_list, 0, 1, bones, 1, poses, 1, animations, 1, 0, 0, 0, 0, 0, 0, 0];
    return tprint("INTERQUAKEMODEL\0%0%0", bytes_of(header), builder_to_string(*body,, temp));
}

arms_as_vox :: () -> string {
    DEPTH :: 16;
    VOXEL_BYTES :: 4;
    voxels: [..] u8;
    voxels.allocator = temp;
    colors: [256] Color;
    for arm, number: ARMS {
        colors[number] = arm.color;
        for x: cast(int) arm.from.x..cast(int) arm.to.x - 1 for y: cast(int) arm.from.y..cast(int) arm.to.y - 1 for z: cast(int) arm.from.z..cast(int) arm.to.z - 1 {
            array_add(*voxels, xx x, xx (DEPTH - 1 - z), xx y, xx (number + 1));
        }
    }
    size := u32.[12, 0, 6, DEPTH, 4];
    lengths := u32.[xx (4 + voxels.count), 0, xx (voxels.count / VOXEL_BYTES)];
    palette := u32.[size_of(type_of(colors)), 0];
    parts := tprint("SIZE%0XYZI%0%0RGBA%0%0", bytes_of(size), bytes_of(lengths), bytes_of(voxels), bytes_of(palette), bytes_of(colors));
    return tprint("VOX %0MAIN%0%0", bytes_of(u32.[150]), bytes_of(u32.[0, xx parts.count]), parts);
}

FOUR_BYTES_FOR_COORDINATES_AND_COLORS :: 0b1000_0010;
DIFFUSE_PICTURE :: 128;
TRIANGLE :: 0x30;

part :: (name: string, content: string) -> string {
    return tprint("%0%0%0", name, bytes_of(u32.[xx (content.count + 8)]), content);
}

pictures_as_m3d :: () -> string {
    names, vertices, materials, pictures: String_Builder;
    for *String_Builder.[*names, *vertices, *materials, *pictures] it.*.allocator = temp;
    append(*names, "\0");
    for NAMED_PICTURES {
        name := cast(u8) builder_string_length(*names);
        print_to_builder(*names, "%\0", it.name);
        append(*materials, part("MTRL", bytes_of(u8.[name, DIFFUSE_PICTURE, name])));
        if it.color.a && !it.file append(*pictures, part("ASET", tprint("%0%0", bytes_of(u8.[name]), picture_of(it.color, it.type))));
    }
    for Vector3.[.{0, 0, 0}, .{1, 0, 0}, .{0, 1, 0}] append(*vertices, tprint("%0%0", bytes_of(float32.[it.x, it.y, it.z, 1, 0]), bytes_of(u8.[255])));
    header := part("HEAD", tprint("%0%0%0", bytes_of(float32.[1]), bytes_of(u32.[FOUR_BYTES_FOR_COORDINATES_AND_COLORS]), builder_to_string(*names,, temp)));
    return part("3DMO", tprint("%0%0%0%0%0OMD3", header, part("VRTS", builder_to_string(*vertices,, temp)), builder_to_string(*materials,, temp),
        part("MESH", bytes_of(u8.[TRIANGLE, 0, 1, 2])), builder_to_string(*pictures,, temp)));
}

arms_as_m3d :: (painted := false) -> string {
    NAMES :: "\0red\0green\0blue\0bone\0x\0y\0z\0paint.png\0broken.png\0";
    ORIGIN :: #run cast(u8) (ARMS.count * CORNERS_OF_AN_ARM);
    LAST_FRAME :: 17 * 60;
    LENGTH :: 17 * 61;
    name_at :: (name: string) -> u8 {
        return cast(u8) find_index_from_left(NAMES, tprint("\0%\0", name)) + 1;
    }

    vertices, materials, faces, animations: String_Builder;
    for *String_Builder.[*vertices, *materials, *faces, *animations] it.*.allocator = temp;
    for arm, number: ARMS {
        DIFFUSE :: 0;
        AMBIENT_PICTURE :: 129;
        BUMP_PICTURE :: 134;
        name := name_at(arm.name);
        color := tprint("%0%0", bytes_of(u8.[DIFFUSE]), bytes_of(Color.[arm.color]));
        paint, broken := name_at("paint.png"), name_at("broken.png");
        pictures := bytes_of(u8.[DIFFUSE_PICTURE, paint, AMBIENT_PICTURE, paint, BUMP_PICTURE, broken]);
        append(*materials, part("MTRL", tprint("%0%0", bytes_of(u8.[name]), ifx painted then pictures else color)));
        append(*faces, bytes_of(u8.[0, name]));
        for corner, i: corners_of(arm) {
            append(*vertices, tprint("%0%0", bytes_of(float32.[corner.x, corner.y, corner.z, 1, 0]), bytes_of(u8.[0])));
            if i % 3 == 0 append(*faces, bytes_of(u8.[TRIANGLE]));
            append(*faces, bytes_of(u8.[xx (number * CORNERS_OF_AN_ARM + i)]));
        }
    }
    append(*vertices, tprint("%0%0", bytes_of(float32.[0, 0, 0, 1, 0]), bytes_of(u8.[255])));
    for string.["x", "y", "z"] {
        turn := float32.[0, 0, 0, 0.70710677, 0];
        turn[it_index] = turn[3];
        append(*vertices, tprint("%0%0", bytes_of(turn), bytes_of(u8.[255])));
        start := tprint("%0%0%0", bytes_of(u8.[name_at(it)]), bytes_of(u16.[2]), bytes_of(u32.[LENGTH]));
        first := tprint("%0%0", bytes_of(u32.[0]), bytes_of(u8.[1, 0, ORIGIN, ORIGIN]));
        last := tprint("%0%0", bytes_of(u32.[LAST_FRAME]), bytes_of(u8.[1, 0, ORIGIN, xx (ORIGIN + 1 + it_index)]));
        append(*animations, part("ACTN", tprint("%0%0%0", start, first, last)));
    }
    header := part("HEAD", tprint("%0%0%0", bytes_of(float32.[1]), bytes_of(u32.[FOUR_BYTES_FOR_COORDINATES_AND_COLORS]), NAMES));
    bones := part("BONE", bytes_of(u8.[1, 1, 255, name_at("bone"), ORIGIN, ORIGIN, 0]));
    return part("3DMO", tprint("%0%0%0%0%0%0OMD3", header, part("VRTS", builder_to_string(*vertices,, temp)), bones,
        builder_to_string(*materials,, temp), part("MESH", builder_to_string(*faces,, temp)), builder_to_string(*animations,, temp)));
}

#import "Basic";
#import "String";
File :: #import "File";
