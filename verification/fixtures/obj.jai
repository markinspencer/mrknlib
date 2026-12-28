#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "model_checks.jai";
mrknlib :: #import "mrknlib";

HOUSE :: #string END
# A house
mtllib colors of the house.mtl
o front
v 0 0 0
v 2 0 0
v 2 2 0
v 1 3 0
v 0 2 0
vt 0 0
vt 1 0.25
vt 0.5
vn 0 0 1
vn 1 0 0
usemtl red paint
f 1/1/1 2/2/1 3/3/2 4/1/1 5/2/1
usemtl wood
f 1/1/1 2/2/1 3/3/2
END

COLORS :: #string END
newmtl red paint
Kd 0.8 0.2 0
Ks 0.5 0.5 0.5
Ke 0 0 1
Ns 20
newmtl wood
Kd 0.1 0.1 0.1
map_Kd wood planks.png
END

COLORS_NAME :: "colors of the house.mtl";

open :: (file: *mrknlib.Obj_File, text: string, name := "sample.obj") -> error: string {
    error := mrknlib.open_obj(file, place_before_guard_page(cast([] u8) text), name);
    return error;
}

model_from :: (text: string, name := "sample.obj", allowance := mrknlib.MOST_MODEL_BYTES) -> Model, error: string {
    push_allocator(counting);
    file := mrknlib.Obj_File.{allowance = .{bytes = allowance}};
    defer mrknlib.close_obj(*file);
    error := open(*file, text, name);
    if error return .{}, error;
    model:, error = mrknlib.obj_model(*file);
    return model, error;
}

expect_model :: (name: string, text: string, file_name := "sample.obj") -> Model {
    model, error := model_from(text, file_name);
    require(!error, "%: %", name, error);
    require(model.meshes.count == model.mesh_material.count, "% has % meshes and % material numbers", name, model.meshes.count, model.mesh_material.count);
    return model;
}

write :: (name: string, text: string) {
    saved, error := save_file_data(in_folder(name), cast([] u8) text);
    require(saved, "the fixture could not write %: %", name, error);
}

check_house :: () {
    write(COLORS_NAME, COLORS);
    model := expect_model("the house", HOUSE, in_folder("house.obj"));
    require(!messages.count, "the house gives the messages %", messages);
    require(model.meshes.count == 2, "the house has % meshes", model.meshes.count);
    wall := model.meshes[0];
    require(wall.vertex_count == 9 && wall.triangle_count == 3, "the wall has % vertices and % triangles", wall.vertex_count, wall.triangle_count);
    expect_floats("the positions of the wall", wall.vertices,
        0, 0, 0, 2, 0, 0, 2, 2, 0,
        0, 0, 0, 2, 2, 0, 1, 3, 0,
        0, 0, 0, 1, 3, 0, 0, 2, 0);
    expect_floats("the texture coordinates of the wall", wall.texcoords,
        0, 1, 1, 0.75, 0.5, 1,
        0, 1, 0.5, 1, 0, 1,
        0, 1, 0, 1, 1, 0.75);
    expect_floats("the normals of the wall", wall.normals,
        0, 0, 1, 0, 0, 1, 1, 0, 0,
        0, 0, 1, 1, 0, 0, 0, 0, 1,
        0, 0, 1, 0, 0, 1, 0, 0, 1);
    require(!wall.indices && !wall.colors, "the wall has indices or colors");
    door := model.meshes[1];
    require(door.vertex_count == 3 && door.triangle_count == 1, "the door has % vertices and % triangles", door.vertex_count, door.triangle_count);
    expect_floats("the positions of the door", door.vertices, 0, 0, 0, 2, 0, 0, 2, 2, 0);

    expect_same("the materials of the meshes", model.mesh_material, 0, 1);
    require(model.materials.count == 2, "the house has % materials", model.materials.count);
    red, wood := model.materials[0].maps, model.materials[1].maps;
    expect_same("the colors of the red paint", Color.[red[MaterialMapIndex.DIFFUSE].color, red[MaterialMapIndex.SPECULAR].color, red[MaterialMapIndex.EMISSION].color],
        .{204, 51, 0, 255}, .{128, 128, 128, 255}, .{0, 0, 255, 255});
    require(red[MaterialMapIndex.NORMAL].value == 20, "the red paint has the shininess %", red[MaterialMapIndex.NORMAL].value);
    require(wood[MaterialMapIndex.DIFFUSE].color == WHITE, "a material with a picture has the color %", wood[MaterialMapIndex.DIFFUSE].color);
    require(!model.id && !wall.id, "the reader gave out numbers");
    free_model(model);
}

POINTS :: "v 0 0 0\nv 1 0 0\nv 0 1 0\nvt 0 0\nvn 0 0 1\n";

check_spellings :: () {
    Spelling :: struct { name: string; text: string; }
    SPELLINGS :: Spelling.[
        .{"plain numbers", "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n"},
        .{"no line end at the end", "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3"},
        .{"Windows line ends", "v 0 0 0\r\nv 1 0 0\r\nv 0 1 0\r\nf 1 2 3\r\n"},
        .{"old Mac line ends", "v 0 0 0\rv 1 0 0\rv 0 1 0\rf 1 2 3\r"},
        .{"a byte order mark", "\uFEFFv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n"},
        .{"tabs and more spaces", "  v\t0  0 0 \nv 1 0\t0\n\n\tv 0 1 0\nf  1 2\t 3  \n"},
        .{"signs and exponents", "v +0.0 -0 0e5\nv 1e0 .0 0.\nv 0 10E-1 0\nf 1 2 3\n"},
        .{"more numbers behind a position", "v 0 0 0 1\nv 1 0 0 0.5 0.5 0.5\nv 0 1 0 1\nf 1 2 3\n"},
        .{"negative numbers", "v 9 9 9\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf -3 -2 -1\nv 8 8 8\n"},
        .{"faces before their positions", "f 1 2 3\nv 0 0 0\nv 1 0 0\nv 0 1 0\n"},
        .{"joined lines", "v 0 0 \\\n0\nv 1 0 0\nv 0 1 0\nf 1 \\\n 2\\\n 3\n"},
        .{"joined Windows lines", "v 0 0 \\\r\n0\r\nv 1 0 0\r\nv 0 1 0\r\nf 1 \\\r\n 2\\\r\n 3\r\n"},
        .{"a comment that ends in a backslash", "# C:\\models\\\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n"},
        .{"a comment behind a face", "v 0 0 0\nv 1 0 0\nv 0 1 0 # top\nf 1 2 3 # 1 2 3\n"},
        .{"empty places behind the position", "v 0 0 0\nv 1 0 0\nv 0 1 0\nf 1/ 2// 3\n"},
        .{"records without meaning here", "v 0 0 0\nv 1 0 0\nv 0 1 0\ns off\nl 1 2\np 1\nvp 1 2\nvertex\nf 1 2 3\ns 1\n"},
    ];
    for SPELLINGS {
        model := expect_model(it.name, it.text);
        require(model.meshes.count == 1 && model.meshes[0].triangle_count == 1, "% gives % meshes", it.name, model.meshes.count);
        expect_floats(tprint("the positions with %", it.name), model.meshes[0].vertices, 0, 0, 0, 1, 0, 0, 0, 1, 0);
        require(!model.meshes[0].texcoords && !model.meshes[0].normals, "% gives texture coordinates or normals", it.name);
        require(model.materials.count == 1 && model.materials[0].maps[MaterialMapIndex.DIFFUSE].color == WHITE, "% does not give the default material", it.name);
        free_model(model);
    }
}

check_missing_values :: () {
    model := expect_model("corners without a texture coordinate or normal", tprint("%f 1/1/1 2//1 3/-1\no next\nf 1/1 2/1 3/1\no last\nf 1//1 2//-1 3//1\n", POINTS));
    require(model.meshes.count == 3, "three objects give % meshes", model.meshes.count);
    expect_floats("the texture coordinates of mesh 0", model.meshes[0].texcoords, 0, 1, 0, 0, 0, 1);
    expect_floats("the normals of mesh 0", model.meshes[0].normals, 0, 0, 1, 0, 0, 1, 0, 1, 0);
    require(model.meshes[1].texcoords.count == 6 && !model.meshes[1].normals, "mesh 1 has % and %", model.meshes[1].texcoords, model.meshes[1].normals);
    require(!model.meshes[2].texcoords && model.meshes[2].normals.count == 9, "mesh 2 has % and %", model.meshes[2].texcoords, model.meshes[2].normals);
    free_model(model);
}

check_parts :: () {
    Part :: struct { triangles: s64; material: s64; }
    Case :: struct { name: string; text: string; parts: [] Part; }
    CASES :: Case.[
        .{"one object", "o a\nf 1 2 3\nf 1 2 3\n", .[.{2, 0}]},
        .{"two objects", "o a\nf 1 2 3\no b\nf 1 2 3\nf 1 2 3\n", .[.{1, 0}, .{2, 0}]},
        .{"two groups", "g a\nf 1 2 3\ng b\nf 1 2 3\n", .[.{1, 0}, .{1, 0}]},
        .{"objects and groups without faces", "o a\ng b\ng c\nf 1 2 3\ng d\no e\n", .[.{1, 0}]},
        .{"a material within a group", "g a\nusemtl red paint\nf 1 2 3\nusemtl wood\nf 1 2 3\n", .[.{1, 0}, .{1, 1}]},
        .{"back to the first material", "usemtl wood\nf 1 2 3\nusemtl red paint\nf 1 2 3\nusemtl wood\nf 1 2 3 1\n", .[.{1, 1}, .{1, 0}, .{2, 1}]},
        .{"the same material again", "usemtl wood\nf 1 2 3\nusemtl wood\nf 1 2 3\n", .[.{2, 1}]},
        .{"a material that goes on in the next group", "usemtl wood\ng a\nf 1 2 3\ng b\nf 1 2 3\n", .[.{1, 1}, .{1, 1}]},
        .{"faces before the first material", "f 1 2 3\nusemtl wood\nf 1 2 3\n", .[.{1, 0}, .{1, 1}]},
    ];
    for CASES {
        model := expect_model(it.name, tprint("mtllib %1\n%2%3", COLORS_NAME, POINTS, it.text), in_folder("parts.obj"));
        require(model.meshes.count == it.parts.count, "% gives % meshes instead of %", it.name, model.meshes.count, it.parts.count);
        for part, i: it.parts {
            require(model.meshes[i].triangle_count == part.triangles && model.mesh_material[i] == part.material,
                "%: mesh % has % triangles and the material %", it.name, i, model.meshes[i].triangle_count, model.mesh_material[i]);
        }
        free_model(model);
    }
}

check_materials :: () {
    STRANGE :: "Kd 1 1 1\r\nNewMtl  shiny blue \r\nKD 0.5\r\nKs 2 -1 0.2\r\nKa 1 1 1\r\nmap_KD -s 2 2 1 -o 0.5 -clamp on my picture.png\r\nmap_Bump -bm 0.3 -s 1 bumps.png\r\nmap_Ks -imfchan l shine.png\r\ndisp #1.png\r\nnewmtl plain\r\nmap_Kd old.png\r\nmap_Kd \r\nbump new.png\r\nillum 2\r\nnewmtl plain\r\nKd 1 0 0";
    write("strange.mtl", STRANGE);
    write("loose.mtl", "Kd 0 0 1\nmap_Kd wood planks.png\nnewmtl loose\n");
    push_allocator(counting);
    file: mrknlib.Obj_File;
    error := open(*file, tprint("mtllib ./strange.mtl\nmtllib loose.mtl\nmtllib %\n%2usemtl plain\nf 1 2 3\n", COLORS_NAME, POINTS), in_folder("strange.obj"));
    require(!error && !messages.count, "the strange materials give the error \"%\" and the messages %", error, messages);
    model:, error = mrknlib.obj_model(*file);
    require(!error && model.materials.count == 6, "three material files give % materials and the error \"%\"", model.materials.count, error);
    expect_same("the first of two materials with the same name", model.mesh_material, 1);
    require(file.materials[0].name == "shiny blue", "the first material is \"%\"", file.materials[0].name);
    expect_same("the pictures of the blue", file.materials[0].pictures, "my picture.png", "shine.png", "bumps.png", "#1.png");
    expect_same("the pictures of the plain", file.materials[1].pictures, "", "", "new.png", "");
    blue, plain := model.materials[0].maps, model.materials[1].maps;
    expect_same("the colors of the strange materials", Color.[blue[MaterialMapIndex.DIFFUSE].color, blue[MaterialMapIndex.SPECULAR].color, plain[MaterialMapIndex.DIFFUSE].color],
        WHITE, .{255, 0, 51, 255}, .{0, 0, 0, 255});
    expect_same("the last material of a file after the start of the next file", Color.[model.materials[2].maps[MaterialMapIndex.DIFFUSE].color], .{255, 0, 0, 255});
    expect_same("the color of the red paint in the third file", Color.[model.materials[4].maps[MaterialMapIndex.DIFFUSE].color], .{204, 51, 0, 255});
    free_model(model);
    mrknlib.close_obj(*file);

    write("gray.mtl", "newmtl gray\nKd 0.2\n");
    model, error = model_from(tprint("mtllib gray.mtl\n%usemtl gray\nf 1 2 3\n", POINTS), in_folder("gray.obj"));
    require(!error, "a color with one number: %", error);
    expect_same("a color with one number", Color.[model.materials[0].maps[MaterialMapIndex.DIFFUSE].color], .{51, 51, 51, 255});
    free_model(model);
}

NAMED :: "newmtl Brick Red\nnewmtl Lawn \\\n  Green\nnewmtl Paint #2\nnewmtl Sky # above\nnewmtl Wood\nnewmtl Paint\nnewmtl Oak\nnewmtl Oak #2 dark\n";

check_names :: () {
    Case :: struct { name: string; text: string; material: s64; }
    CASES :: Case.[
        .{"a name on the next line", "usemtl \\\r\nLawn Green\r\n", 1},
        .{"a name on two lines", "usemtl Lawn \\\n Green\n", 1},
        .{"a name on three lines without spaces", "usemtl\\\nLawn\\\n\\\nGreen\n", 1},
        .{"a comment behind a name", "usemtl Lawn Green # grass\n", 1},
        .{"two comments behind a name", "usemtl Lawn Green\t# grass # moss\n", 1},
        .{"a hash in a name", "usemtl Paint #2\n", 2},
        .{"a hash in a name before a comment", "usemtl Paint #2 # blue\n", 2},
        .{"two comments behind a name with a hash", "usemtl Oak #2 dark # wood # tree\n", 7},
        .{"a comment behind the name of the material", "usemtl Sky\n", 3},
        .{"different comments behind both names", "usemtl Sky # below\n", 3},
        .{"a comment that ends in a backslash", "usemtl Wood # C:\\models\\\n", 4},
        .{"a hash at the end of a word", "usemtl Wood#\n", 0},
        .{"a name that begins like another", "usemtl Paint\n", 5},
        .{"an unknown record on two lines", "usemtl Wood\nusemap a \\\nusemtl Sky\n", 4},
    ];
    write("names.mtl", NAMED);
    write("my names.mtl", NAMED);
    write("names #1.mtl", NAMED);
    for library: string.["names.mtl", "my \\\n names.mtl", "\\\nnames.mtl", "names.mtl # all of them", "names #1.mtl", "names #1.mtl # all of them", "names #1.mtl # all # of them"] for CASES {
        name := tprint("% in \"%\"", it.name, library);
        model := expect_model(name, tprint("mtllib %1\n%2%3f 1 2 3\n", library, POINTS, it.text), in_folder("named.obj"));
        expect_same(tprint("the materials with %", name), model.mesh_material, it.material);
        require(model.materials.count == 8 && model.meshes[0].triangle_count == 1, "% gives % materials and % triangles", name, model.materials.count, model.meshes[0].triangle_count);
        free_model(model);
        forget_messages();
    }
}

check_name_with_many_hashes :: () {
    long: String_Builder;
    append(*long, "Oak");
    for 1..62 append(*long, " #n");
    shorter := builder_to_string(*long);
    write("hashes.mtl", tprint("newmtl Oak\nnewmtl %1\nnewmtl %1 #n\n", shorter));
    model := expect_model("a name with 63 hashes before a comment", tprint("mtllib hashes.mtl\n%usemtl % #n # wood\nf 1 2 3\n", POINTS, shorter), in_folder("hashes.obj"));
    expect_same("the materials with 63 hashes before a comment", model.mesh_material, 2);
    free_model(model);
}

check_lists_of_material_files :: () {
    Case :: struct { line: string; materials: s64; messages: s64; missing: string; }
    CASES :: Case.[
        .{"red.mtl green.mtl", 2, 0, ""},
        .{"red.mtl \\\n green.mtl # both", 2, 0, ""},
        .{"red.mtl gone.mtl green.mtl", 2, 1, "\"gone.mtl\""},
        .{"gone.mtl lost.mtl", 1, 3, "\"gone.mtl lost.mtl\""},
        .{"red.mtl green.mtl\nmtllib green.mtl red.mtl\nmtllib red.mtl", 2, 0, ""},
        .{"one two.mtl", 3, 0, ""},
        .{"red.mtl #2 # both", 3, 0, ""},
    ];
    write("red.mtl", "newmtl red\n");
    write("green.mtl", "newmtl green\n");
    write("two.mtl", "newmtl wrong\n");
    for string.["one two.mtl", "red.mtl #2"] write(it, "newmtl blue\nnewmtl green\nnewmtl red\n");
    for CASES {
        model := expect_model(it.line, tprint("mtllib %\n%2usemtl red\nf 1 2 3\nusemtl green\nf 1 2 3\n", it.line, POINTS), in_folder("list.obj"));
        require(model.materials.count == it.materials, "\"%\" gives % materials", it.line, model.materials.count);
        require(messages.count == it.messages && (!messages || contains(messages[0], it.missing)), "\"%\" gives the messages %", it.line, messages);
        if it.materials == 2 expect_same(tprint("the materials with \"%\"", it.line), model.mesh_material, 0, 1);
        if it.materials == 3 expect_same(tprint("the materials with \"%\"", it.line), model.mesh_material, 2, 1);
        free_model(model);
        forget_messages();
    }
}

check_unknown_materials :: () {
    Case :: struct { name: string; library: string; }
    CASES :: Case.[
        .{"an empty material file", ""},
        .{"a material file with only a comment", "# Blender output\n"},
        .{"a material file without a name", "Kd 0 1 0\n"},
        .{"a material file with another name", "newmtl red paint\nKd 1 1 1\n"},
    ];
    FACES :: "usemtl gold\nf 1 2 3\nusemtl silver # shiny\nf 1 2 3\nusemtl gold\nf 1 2 3\nusemtl\nf 1 2 3\n";
    for CASES {
        write("unknown.mtl", it.library);
        model := expect_model(it.name, tprint("mtllib unknown.mtl\n%1%2", POINTS, FACES), in_folder("unknown.obj"));
        require(messages.count == 2, "% gives the messages %", it.name, messages);
        require(contains(messages[0], "unknown.obj: Line 7: There is no material \"gold\" in \"unknown.mtl\"."), "% gives the message %", it.name, messages[0]);
        require(contains(messages[1], "Line 9: There is no material \"silver"), "% gives the message %", it.name, messages[1]);
        require(model.meshes.count == 1 && model.materials.count == 1 && model.materials[0].maps[MaterialMapIndex.DIFFUSE].color == WHITE, "% gives % meshes", it.name, model.meshes.count);
        free_model(model);
        forget_messages();
    }

    model := expect_model("no material file", tprint("%usemtl gold\nf 1 2 3\n", POINTS));
    require(messages.count == 1 && contains(messages[0], "no material \"gold\", because the file names no material file"), "no material file gives the messages %", messages);
    free_model(model);
    forget_messages();
}

check_pictures :: () {
    push_allocator(counting);
    GREEN_PIXEL :: Color.{10, 250, 20, 255};
    save_file_data(in_folder("wood planks.png"), png(1, GREEN_PIXEL,, allocator = temp));
    file: mrknlib.Obj_File;
    error := open(*file, HOUSE, in_folder("house.obj"));
    require(!error, "the house: %", error);
    image:, error = mrknlib.obj_image(*file, file.materials[1].pictures[0]);
    require(!error && image.width == 1 && get_image_color(image, 0, 0) == GREEN_PIXEL, "the wood picture is % and the error \"%\"", image, error);
    unload_image(image);

    for string.["../wood planks.png", "C:/wood planks.png", "/wood planks.png"] {
        image, error = mrknlib.obj_image(*file, it);
        require(error && !contains(error, "ould not") && !image.data, "the picture % gives the error \"%\"", it, error);
    }
    RED_PIXEL :: Color.{250, 10, 20, 255};
    save_file_data(in_folder("oak #1.png"), png(1, GREEN_PIXEL,, allocator = temp));
    save_file_data(in_folder("oak #1.png #2.png"), png(1, RED_PIXEL,, allocator = temp));
    write("spelled.mtl", "newmtl a\nmap_Kd wood \\\n planks.png\nnewmtl b\nmap_Kd wood planks.png # oak\nnewmtl c\nmap_Kd oak #1.png\nnewmtl d\nmap_Kd -s 1 1 1 \\\r\n oak #1.png # oak\nnewmtl e\nmap_Kd oak #1.png # oak # wood\nnewmtl f\nmap_Kd oak #1.png #2.png # oak\n");
    spelled: mrknlib.Obj_File;
    error = open(*spelled, tprint("mtllib spelled.mtl\n%f 1 2 3\n", POINTS), in_folder("spelled.obj"));
    require(!error && spelled.materials.count == 6, "the spelled pictures give the error \"%\" and % materials", error, spelled.materials.count);
    for spelled.materials {
        image, error = mrknlib.obj_image(*spelled, it.pictures[0]);
        wanted := ifx it.name == "f" then RED_PIXEL else GREEN_PIXEL;
        require(!error && image.width == 1 && get_image_color(image, 0, 0) == wanted, "the picture \"%\" is % and the error \"%\"", it.pictures[0], image, error);
        unload_image(image);
    }
    mrknlib.close_obj(*spelled);

    image, error = mrknlib.obj_image(*file, "gone.png");
    require(contains(error, "gone.png") && !image.data, "a missing picture gives the error \"%\"", error);
    file.allowance.picture_bytes = 0;
    for string.["wood planks.png", "lost.png"] {
        image, error = mrknlib.obj_image(*file, it);
        require(contains(error, "4 GiB") && !image.data, "a picture past the limit gives the error \"%\"", error);
    }
    mrknlib.close_obj(*file);
}

check_repeated_broken_picture :: () {
    push_allocator(counting);
    save_file_data(in_folder("broken.png"), NewArray(NO_PICTURE_BYTES, u8,, temp));
    materials: String_Builder;
    materials.allocator = temp;
    for 1..100 print_to_builder(*materials, "newmtl m%\nmap_Kd broken.png\n", it);
    write("repeated.mtl", builder_to_string(*materials,, temp));
    text := tprint("mtllib repeated.mtl\n%f 1 2 3\n", POINTS);
    file: mrknlib.Obj_File;
    start := cost_so_far();
    error := open(*file, text, in_folder("repeated.obj"));
    require(!error && file.materials.count == 100, "100 materials give % and the error \"%\"", file.materials.count, error);
    for file.materials {
        image:, error = mrknlib.obj_image(*file, it.pictures[0]);
        require(contains(error, "broken.png") && !image.data, "a broken picture in the material % gives the error \"%\"", it.name, error);
    }
    mrknlib.close_obj(*file);
    expect_small_cost("a broken picture in 100 materials", start);
}

expect_left_out :: (name: string, library: string, expected: string) {
    model := expect_model(name, tprint("mtllib %\n%2usemtl red paint\nf 1 2 3\nusemtl wood\nf 1 2 3\n", library, POINTS), in_folder("left.obj"));
    require(messages.count == 3 && contains(messages[0], expected), "% gives the messages % instead of \"%\"", name, messages, expected);
    require(contains(messages[1], "no material \"red paint\"") && contains(messages[2], "no material \"wood\""), "% gives the messages %", name, messages);
    require(model.materials.count == 1 && model.meshes.count == 1 && model.materials[0].maps[MaterialMapIndex.DIFFUSE].color == WHITE,
        "% gives % meshes and % materials", name, model.meshes.count, model.materials.count);
    free_model(model);
    forget_messages();
}

check_left_out_materials :: () {
    write("broken.mtl", tprint("%Kd 1 none 1\n", COLORS));
    write("short.mtl", "newmtl red paint\n\nKd 1 1\n");
    write("dull.mtl", "newmtl red paint\nNs 1e39\n");
    expect_left_out("a missing material file", "gone.mtl", "gone.mtl");
    expect_left_out("a material file above the model", "../colors.mtl", "outside the folder");
    expect_left_out("a damaged color", "broken.mtl", "Line 9: \"none\" is not a finite number.");
    expect_left_out("a color with two numbers", "short.mtl", "Line 3: A color needs one or three numbers.");
    expect_left_out("a shininess without an end", "dull.mtl", "Line 2: \"1e39\" is not a finite number.");

    model := expect_model("unknown materials", tprint("mtllib broken.mtl\nmtllib %\n%2usemtl gold\nf 1 2 3\nusemtl silver\nf 1 2 3\n", COLORS_NAME, POINTS), in_folder("gold.obj"));
    require(messages.count == 3 && contains(messages[1], "Line 8: There is no material \"gold\" in its 2 material files."), "unknown materials give the messages %", messages);
    require(model.materials.count == 2 && model.meshes.count == 1, "unknown materials give % meshes", model.meshes.count);
    expect_same("the material of the faces", model.mesh_material, 0);
    free_model(model);
    forget_messages();
}

Damage :: struct {
    text: string;
    error: string;
}

DAMAGES :: Damage.[
    .{"", "It has no faces."},
    .{"v 0 0 0\nl 1 1\n", "It has no faces."},
    .{"v 0 0\nf 1 1 1\n", "Line 1: A position needs three numbers."},
    .{"v 0 0 0\nv\nf 1 1 1\n", "Line 2: A position needs three numbers."},
    .{"v 0 0 zero\nf 1 1 1\n", "Line 1: \"zero\" is not a finite number."},
    .{"v 0 nan 0\nf 1 1 1\n", "Line 1: \"nan\" is not a finite number."},
    .{"v 0 1e39 0\nf 1 1 1\n", "Line 1: \"1e39\" is not a finite number."},
    .{"v 0 0 1,5\nf 1 1 1\n", "Line 1: \"1,5\" is not a finite number."},
    .{"v 0 0 0.111111111111111111111111111111111111111111111111111111111111111\nf 1 1 1\n", "is not a finite number."},
    .{"v 0 0 1-2\nf 1 1 1\n", "Line 1: \"1-2\" is not a finite number."},
    .{"v 0 0 0\nvn 0 1\nf 1 1 1\n", "Line 2: A normal needs three numbers."},
    .{"v 0 0 0\nvt\nf 1 1 1\n", "Line 2: A texture coordinate needs a number."},
    .{"v 0 0 0\nvt 1 a\nf 1 1 1\n", "Line 2: \"a\" is not a finite number."},
    .{"v 0 0 0\n\n# a\nf 1 1\n", "Line 4: A face needs at least three corners."},
    .{"v 0 0 0\r\n\r\n# a\r\nf\r\n", "Line 4: A face needs at least three corners."},
    .{"v 0 0 0\nf 1 1 \\\n 1 \\\n 2\n", "Line 4: A corner uses the position 2, but there are only 1."},
    .{"v 0 0 0\nf 1 0 1\n", "Line 2: A corner uses the position 0, but there are only 1."},
    .{"v 0 0 0\nf 1 1 -2\nv 0 0 0\n", "Line 2: A corner uses the position -2, but there are only 1."},
    .{"v 0 0 0\nf 1 1 4294967297\n", "A corner uses the position 4294967297, but there are only 1."},
    .{"v 0 0 0\nf 1 1 -9223372036854775808\n", "A corner uses the position -9223372036854775808, but there are only 1."},
    .{"v 0 0 0\nf 1 1 99999999999999999999\n", "is not the number of a position."},
    .{"v 0 0 0\nf 1 1 1.5\n", "\"1.5\" is not the number of a position."},
    .{"v 0 0 0\nvt 0 0\nf 1 1 /1\n", "\"\" is not the number of a position."},
    .{"v 0 0 0\nf 1 1/1 1\n", "A corner uses the texture coordinate 1, but there are only 0."},
    .{"v 0 0 0\nf 1 1//1 1\n", "A corner uses the normal 1, but there are only 0."},
    .{"v 0 0 0\nvn 0 0 1\nf 1 1//-2 1\n", "A corner uses the normal -2, but there are only 1."},
    .{"v 0 0 0\nvt 0 0\nvn 0 0 1\nf 1 1/1/1/1 1\n", "\"1/1\" is not the number of a normal."},
];

expect_error :: (name: string, text: string, expected: string, allowance := mrknlib.MOST_MODEL_BYTES) {
    before := live_allocations;
    largest_request = 0;
    model, error := model_from(text, allowance = allowance);
    require(contains(error, expected) && !model.meshes, "% gives the error \"%\" instead of \"%\"", name, error, expected);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
    require(largest_request < 1 << 16, "% allocated % bytes", name, largest_request);
}

check_damaged_text :: () {
    for DAMAGES expect_error(tprint("\"%\"", it.text), it.text, it.error);
}

expect_sound :: (name: string, model: Model, before: s64) {
    for model.meshes {
        corners := it.vertex_count;
        require(corners > 0 && corners == 3 * it.triangle_count && it.vertices.count == 3 * corners, "% gives a mesh with % vertices", name, corners);
        require(!it.texcoords || it.texcoords.count == 2 * corners, "% gives % texture numbers for % vertices", name, it.texcoords.count, corners);
        require(!it.normals || it.normals.count == 3 * corners, "% gives % normal numbers for % vertices", name, it.normals.count, corners);
        for it.vertices require(is_finite(it), "% gives a position that is not finite", name);
        require(model.mesh_material[it_index] < model.materials.count, "% gives a material past the last one", name);
    }
    free_model(model);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
}

check_cut_files :: () {
    first_triangle := find_index_from_left(HOUSE, "3/3/2 4/1/1");
    second_face := find_index_from_right(HOUSE, "f 1/1/1");
    second_triangle := find_index_from_right(HOUSE, "3/3/2");
    for 0..HOUSE.count - 1 {
        mark := get_temporary_storage_mark();
        defer set_temporary_storage_mark(mark);
        before := live_allocations;
        name := tprint("a house cut to % bytes", it);
        model, error := model_from(slice(HOUSE, 0, it), in_folder("house.obj"));
        cut_face := it <= first_triangle || (it > second_face && it <= second_triangle);
        require(cut_face == !!error, "% gives the error \"%\"", name, error);
        if !error expect_sound(name, model, before);
        require(live_allocations == before, "% left % allocations", name, live_allocations - before);
        forget_messages();
    }
    for 0..COLORS.count - 1 {
        mark := get_temporary_storage_mark();
        defer set_temporary_storage_mark(mark);
        before := live_allocations;
        name := tprint("colors cut to % bytes", it);
        write(COLORS_NAME, slice(COLORS, 0, it));
        model := expect_model(name, HOUSE, in_folder("house.obj"));
        require(model.materials.count <= 2 && (it < COLORS.count - 20 || model.materials.count == 2), "% gives % materials", name, model.materials.count);
        expect_sound(name, model, before);
        forget_messages();
    }
    write(COLORS_NAME, COLORS);
}

check_changed_bits :: () {
    accepted, refused: s64;
    for index: 0..HOUSE.count - 1 for bit: 0..7 {
        mark := get_temporary_storage_mark();
        defer set_temporary_storage_mark(mark);
        damaged := copy_string(HOUSE,, temp);
        damaged[index] ^= cast(u8) (1 << bit);
        before := live_allocations;
        name := tprint("a house with byte % damaged", index);
        model, error := model_from(damaged, in_folder("house.obj"));
        if error refused += 1;
        else {
            accepted += 1;
            expect_sound(name, model, before);
        }
        require(live_allocations == before, "% left % allocations", name, live_allocations - before);
        forget_messages();
    }
    print("% changed bits refused, % still a model\n", refused, accepted);
}

bytes_read_for :: (text: string, bytes: s64, steps: s64) -> s64 {
    file := mrknlib.Obj_File.{allowance = .{bytes = bytes, steps = steps}};
    defer mrknlib.close_obj(*file);
    before := bytes_read_from_files();
    error := open(*file, text, in_folder("limited.obj"));
    require(!error, "a model whose material files are past a limit gives the error \"%\"", error);
    return bytes_read_from_files() - before;
}

check_limits :: () {
    before := live_allocations;
    text := tprint("%f 1/1/1 2/1/1 3/1/1\n", POINTS);
    needed := mrknlib.MOST_MODEL_BYTES;
    for allowance: 0..S64_MAX {
        mark := get_temporary_storage_mark();
        defer set_temporary_storage_mark(mark);
        model, error := model_from(text, allowance = allowance);
        if !error {
            free_model(model);
            needed = allowance;
            break;
        }
        require(contains(error, "1 GiB") && live_allocations == before, "% allowed bytes give the error \"%\" and leave % allocations", allowance, error, live_allocations - before);
    }
    require(needed < 4096, "one triangle needs % bytes", needed);

    word: String_Builder;
    for 1..1000 append(*word, "1a");
    for line: string.["v 0 0 %\nf 1 1 1\n", "v 0 0 0\nf 1 1 %\n"] {
        _, error := model_from(tprint(line, builder_to_string(*word, do_reset = false)));
        require(contains(error, "\"1a1a") && error.count < 200, "a word of 2000 bytes gives the error \"%\"", error);
    }

    groups: String_Builder;
    append(*groups, POINTS);
    for 1..1000 append(*groups, "g\nf 1 2 3\n");
    expect_error("a thousand meshes", builder_to_string(*groups), "1 GiB", allowance = 1000 * size_of(Mesh));

    many, long: String_Builder;
    for 1..1000 append(*many, "newmtl m\n");
    append(*long, "newmtl m\n");
    for 1..1000 append(*long, "# 34567890123456789\n");
    write("many.mtl", builder_to_string(*many));
    write("long.mtl", builder_to_string(*long, do_reset = false));
    for library: string.["many.mtl", "long.mtl"] {
        model, error := model_from(tprint("mtllib %\n%f 1 2 3\n", library, POINTS), in_folder("limited.obj"), allowance = 20000);
        require(!error && model.materials.count == 1, "% gives % materials and the error \"%\"", library, model.materials.count, error);
        require(messages.count == 1 && contains(messages[0], "1 GiB"), "% gives the messages %", library, messages);
        free_model(model);
        forget_messages();
    }

    append(*long, "Kd none\n");
    late := builder_to_string(*long);
    write("late.mtl", late);
    respelled: String_Builder;
    for 1..10 {
        append(*respelled, "mtllib ");
        for 1..it append(*respelled, "./");
        append(*respelled, "late.mtl\n");
    }
    ten_names := tprint("%1%2f 1 2 3\n", builder_to_string(*respelled), POINTS);
    BYTES_OF_TWO, BYTES_OF_HALF, STEPS_OF_THREE :: 50000, 12000, 70000;
    times_read := bytes_read_for(ten_names, bytes = BYTES_OF_TWO, steps = STEPS_OF_THREE) / late.count;
    require(times_read <= 3, "a damaged material file with ten names and steps for three is read % times", times_read);
    require(messages.count == 10, "a damaged material file with ten names gives the messages %", messages);
    for messages {
        reason := ifx it_index < 3 then "Line 1002" else "134,217,728 steps";
        require(contains(it, reason), "name % of a damaged material file gives the message %", it_index, it);
    }
    forget_messages();
    times_read = bytes_read_for(ten_names, bytes = BYTES_OF_HALF, steps = STEPS_OF_THREE) / late.count;
    require(!times_read, "a material file that is larger than the memory limit is read % times", times_read);
    require(messages.count == 10, "a material file with ten names and no memory gives the messages %", messages);
    for messages require(contains(it, "1 GiB"), "name % of a material file without memory gives the message %", it_index, it);
    forget_messages();

    libraries: String_Builder;
    for 1..257 print_to_builder(*libraries, "mtllib %.mtl\nmtllib 1.mtl\n", it);
    expect_error("257 material files", builder_to_string(*libraries), "Line 513: It names more than 256 material files.");
    require(messages.count == 256, "257 missing material files give % messages", messages.count);
    forget_messages();
}

Cabin_Corner :: struct {
    position: Vector3;
    texcoord: Vector2;
}

WALL       :: Vector2.{0.03125, 0.3125};
SHADOW     :: Vector2.{0.03125, 0.1875};
ROOF       :: Vector2.{0.03125, 0.0625};
BASE       :: Vector2.{0.03125, 0.9375};

CABIN :: Cabin_Corner.[
    .{.{-1.5,  -1, 1}, .{0, 1}}, .{.{ 1.5,  -1, 1}, .{1, 1}},
    .{.{ 1.5, 0.5, 1}, .{1, 0}}, .{.{-1.5, 0.5, 1}, .{0, 0}},

    .{.{-1.5, 0.5, 1}, WALL}, .{.{1.5, 0.5, 1}, WALL}, .{.{-0.5, 1.5, 1}, WALL},

    .{.{ 1.5,  -1, -1}, SHADOW}, .{.{-1.5,  -1, -1}, SHADOW},
    .{.{-1.5, 0.5, -1}, SHADOW}, .{.{ 1.5, 0.5, -1}, SHADOW},
    .{.{-0.5, 1.5, -1}, SHADOW},
    .{.{ 1.5,  -1,  1}, SHADOW}, .{.{ 1.5, 0.5,  1}, SHADOW},
    .{.{-1.5,  -1,  1}, SHADOW}, .{.{-1.5, 0.5,  1}, SHADOW},

    .{.{ 1.5, 0.5,  1}, ROOF}, .{.{ 1.5, 0.5, -1}, ROOF},
    .{.{-0.5, 1.5, -1}, ROOF}, .{.{-0.5, 1.5,  1}, ROOF},
    .{.{-1.5, 0.5, -1}, ROOF}, .{.{-1.5, 0.5,  1}, ROOF},

    .{.{-1.5, -1,  1}, BASE}, .{.{-1.5, -1, -1}, BASE},
    .{.{ 1.5, -1, -1}, BASE}, .{.{ 1.5, -1,  1}, BASE}
];

TRIANGLES_OF_THE_CABIN :: s64.[
     0,  1,  2,   0,  2,  3,   4,  5,  6,
     7,  8,  9,   7,  9, 10,  10,  9, 11,
    12,  7, 10,  12, 10, 13,   8, 14, 15,   8, 15,  9,
    16, 17, 18,  16, 18, 19,  19, 18, 20,  19, 20, 21,
    22, 23, 24,  22, 24, 25
];

check_cabin :: () {
    FILE :: "assets/models/cabin.obj";
    text, unreadable := load_file_data(FILE);
    require(!unreadable, "%", unreadable);
    model := expect_model("the cabin", cast(string) text, FILE);
    require(model.meshes.count == 1 && model.meshes[0].triangle_count == 16, "the cabin has % meshes", model.meshes.count);
    positions, texcoords: [..] float32;
    for TRIANGLES_OF_THE_CABIN {
        array_add(*positions, CABIN[it].position.x, CABIN[it].position.y, CABIN[it].position.z);
        array_add(*texcoords, CABIN[it].texcoord.x, CABIN[it].texcoord.y);
    }
    expect_same("the positions of the cabin", model.meshes[0].vertices, ..positions);
    expect_same("the texture coordinates of the cabin", model.meshes[0].texcoords, ..texcoords);
    free_model(model);
}

check_marked_material_file :: () {
    write("marked.mtl", "\uFEFFnewmtl gray\nKd 0.2\n");
    model := expect_model("a material file with a byte order mark", tprint("mtllib marked.mtl\n%usemtl gray\nf 1 2 3\n", POINTS), in_folder("marked.obj"));
    expect_same("the color from a file with a byte order mark", Color.[model.materials[0].maps[MaterialMapIndex.DIFFUSE].color], .{51, 51, 51, 255});
    free_model(model);
}

check_errors_of_the_call :: () {
    write("broken.obj", "v 0 0 0\nf 1 2 3\n");
    model, error := mrknlib.load_obj_model(in_folder("broken.obj"));
    require(begins_with(error, "Could not load ") && ends_with(error, "broken.obj. Line 2: A corner uses the position 2, but there are only 1.") && !model.meshes,
        "a damaged file gives the error \"%\"", error);
    model, error = mrknlib.load_obj_model(in_folder("gone.obj"));
    require(contains(error, "gone.obj") && !model.meshes, "a missing file gives the error \"%\"", error);
}

main :: () {
    heap := context.default_allocator;
    counting = .{count_allocations, *heap};
    context.allocator = temp;
    forget_messages();
    set_trace_log_callback(keep_message);

    make_folder("mrknlib-obj");
    check_house();
    check_spellings();
    check_missing_values();
    check_parts();
    check_materials();
    check_marked_material_file();
    check_names();
    check_name_with_many_hashes();
    check_lists_of_material_files();
    check_unknown_materials();
    check_pictures();
    check_repeated_broken_picture();
    require(!messages.count, "the messages are %", messages);
    check_left_out_materials();
    check_damaged_text();
    check_cut_files();
    check_changed_bits();
    check_limits();
    check_cabin();
    check_errors_of_the_call();
    remove_folder();
    require(!live_allocations, "% allocations are left", live_allocations);
    print("PASS OBJ models\n");
}
