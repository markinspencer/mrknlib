#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "gltf_samples.jai";
File :: #import "File";

ONE_MESH :: "'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{%}}]}]";

check_triangle :: () {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    model := expect_model("one triangle", glb(sample, tprint(ONE_MESH, "'POSITION':0")), 1);
    mesh := model.meshes[0];
    require(mesh.vertex_count == 3 && mesh.triangle_count == 1, "one triangle has % vertices and % triangles", mesh.vertex_count, mesh.triangle_count);
    expect_floats("the corners of one triangle", mesh.vertices, ..TRIANGLE);
    require(!mesh.indices && !mesh.normals && !mesh.texcoords && !mesh.colors, "one triangle got arrays that the file does not have");
    require(model.mesh_material[0] == 0 && model.materials.count == 1, "a mesh without a material does not use the default one");
    require(!mesh.id && !model.id, "the reader gave out numbers");
    free_model(model);
}

check_nodes :: () {
    sample: Sample;
    add_values(*sample, float32.[1, 0, 0, 0, 1, 0, 0, 0, 1], "VEC3", 3);
    add_values(*sample, float32.[HALF_ROOT, HALF_ROOT, 0, 0, 0, 1, 0, 1, 0], "VEC3", 3);
    add_values(*sample, float32.[1, 0, 0, 1, HALF_ROOT, HALF_ROOT, 0, 1, 0, 1, 0, -1], "VEC4", 3);
    add_values(*sample, u16.[0, 1, 2], "SCALAR", 3);
    model := expect_model("several nodes", glb(sample, #string END
        'nodes':[
            {'mesh':0,'translation':[1,0,0],'rotation':[0,0,0.70710678,0.70710678]},
            {'children':[0],'translation':[10,0,0],'scale':[2,2,2]},
            {'mesh':0,'matrix':[2,0,0,0, 0,1,0,0, 0,0,1,0, 5,6,7,1]},
            {'mesh':1,'scale':[-1,1,1]},
            {'name':'empty'},
            {'mesh':0,'matrix':[1,0,0,0, 1,1,0,0, 0,0,1,0, 0,0,0,1]}],
        'meshes':[
            {'primitives':[{'attributes':{'POSITION':0,'NORMAL':1,'TANGENT':2}}]},
            {'primitives':[{'attributes':{'POSITION':0},'indices':3},{'attributes':{'POSITION':0,'TANGENT':2}}]}]
    END), 5);
    expect_floats("the corners in a slanted matrix", model.meshes[4].vertices, 1, 0, 0, 1, 1, 0, 0, 0, 1);
    expect_floats("the corners below a parent", model.meshes[0].vertices, 12, 2, 0, 10, 0, 0, 12, 0, 2);
    expect_floats("the turned normals", model.meshes[0].normals, -HALF_ROOT, HALF_ROOT, 0, 0, 0, 1, -1, 0, 0);
    expect_floats("the corners with a matrix", model.meshes[1].vertices, 7, 6, 7, 5, 7, 7, 5, 6, 8);
    expect_floats("the stretched normals", model.meshes[1].normals, 0.4472136, 0.8944272, 0, 0, 0, 1, 0, 1, 0);
    expect_floats("the stretched tangents", model.meshes[1].tangents, 1, 0, 0, 1, 0.8944272, 0.4472136, 0, 1, 0, 1, 0, -1);
    expect_floats("the mirrored corners", model.meshes[2].vertices, -1, 0, 0, 0, 1, 0, 0, 0, 1);
    for 2..3 {
        mesh := model.meshes[it];
        a, b, c := corner(mesh, 0), corner(mesh, 1), corner(mesh, 2);
        front := normalize(cross(b - a, c - a));
        expect_floats("the front of a mirrored part", .{3, *front.x}, -0.5773503, 0.5773503, 0.5773503);
    }
    expect_floats("the mirrored tangents", model.meshes[3].tangents, -1, 0, 0, -1, -HALF_ROOT, HALF_ROOT, 0, -1, 0, 1, 0, 1);
    free_model(model);
}

corner :: (mesh: Mesh, index: s64) -> Vector3 {
    vertex := ifx mesh.indices then cast(s64) mesh.indices[index] else index;
    return .{mesh.vertices[3 * vertex], mesh.vertices[3 * vertex + 1], mesh.vertices[3 * vertex + 2]};
}

check_component_types :: () {
    sample: Sample;
    parts: [..] string;
    parts.allocator = temp;
    add_part :: (parts: *[..] string, attributes: string, args: ..Any) { array_add(parts, tprint("{'attributes':{%}}", tprint(attributes, ..args))); }

    floats := add_values(*sample, TRIANGLE, "VEC3", 3);
    words := add_values(*sample, u16.[0, 1, 65535, 0, 0, 0, 7, 0, 0], "VEC3", 3);
    signed_words := add_values(*sample, s16.[-32767, -32768, 32767, 0, 0, 0, 0, 0, 0], "VEC3", 3, ",'normalized':true");
    signed_bytes := add_values(*sample, s8.[-127, -128, 127, 5, 0, 0, 0, 0, 0], "VEC3", 3, ",'normalized':false");
    add_part(*parts, "'POSITION':%", words);
    add_part(*parts, "'POSITION':%", signed_words);
    add_part(*parts, "'POSITION':%", signed_bytes);

    add_part(*parts, "'POSITION':%,'TEXCOORD_0':%,'TEXCOORD_1':%", floats,
        add_values(*sample, float32.[0, 0.25, 1, 2, -1, 0.5], "VEC2", 3), add_values(*sample, u8.[0, 255, 51, 0, 0, 0], "VEC2", 3, ",'normalized':true"));
    add_part(*parts, "'POSITION':%,'TEXCOORD_0':%", floats, add_values(*sample, u16.[0, 65535, 13107, 0, 0, 0], "VEC2", 3, ",'normalized':true"));

    add_part(*parts, "'POSITION':%,'COLOR_0':%", floats, add_values(*sample, u8.[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], "VEC4", 3));
    add_part(*parts, "'POSITION':%,'COLOR_0':%", floats, add_values(*sample, u16.[0, 65535, 257, 514, 0, 0, 0, 0, 0], "VEC3", 3));
    add_part(*parts, "'POSITION':%,'COLOR_0':%", floats, add_values(*sample, float32.[0, 1, 0.2, 0.4, 0, 0, 0, 0, 9], "VEC3", 3));

    model := expect_model("component types", glb(sample, tprint("'nodes':[{'mesh':0}],'meshes':[{'primitives':[%]}]", joined(parts))), 8);
    meshes := model.meshes;
    expect_floats("u16 positions", meshes[0].vertices, 0, 1, 65535, 0, 0, 0, 7, 0, 0);
    expect_floats("normalized s16 positions", meshes[1].vertices, -1, -1, 1, 0, 0, 0, 0, 0, 0);
    expect_floats("s8 positions", meshes[2].vertices, -127, -128, 127, 5, 0, 0, 0, 0, 0);
    expect_floats("float texture coordinates", meshes[3].texcoords, 0, 0.25, 1, 2, -1, 0.5);
    expect_floats("u8 texture coordinates", meshes[3].texcoords2, 0, 1, 0.2, 0, 0, 0);
    expect_floats("u16 texture coordinates", meshes[4].texcoords, 0, 1, 0.2, 0, 0, 0);
    expect_same("u8 colors", meshes[5].colors, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12);
    expect_same("u16 colors", meshes[6].colors, 0, 255, 1, 255, 2, 0, 0, 255, 0, 0, 0, 255);
    expect_same("float colors", meshes[7].colors, 0, 255, 51, 255, 102, 0, 0, 255, 0, 0, 255, 255);
    free_model(model);
}

check_quantized_texture_coordinates :: () {
    Case :: struct { extension: string; words, bytes: [6] float32; }
    CASES :: Case.[
        .{"", .[0, 0.0000153, 0.0000305, 1, 0.2, 0], .[0, 1, 0.2, 0.4, 0, 0]},
        .{"'extensionsUsed':['KHR_texture_transform'],", .[0, 0.0000153, 0.0000305, 1, 0.2, 0], .[0, 1, 0.2, 0.4, 0, 0]},
        .{"'extensionsUsed':['KHR_texture_transform','KHR_mesh_quantization'],", .[0, 1, 2, 65535, 13107, 0], .[0, 255, 51, 102, 0, 0]},
        .{"'extensionsRequired':['KHR_mesh_quantization'],", .[0, 1, 2, 65535, 13107, 0], .[0, 255, 51, 102, 0, 0]},
    ];
    for CASES {
        sample: Sample;
        add_values(*sample, TRIANGLE, "VEC3", 3);
        add_values(*sample, u16.[0, 1, 2, 65535, 13107, 0], "VEC2", 3);
        add_values(*sample, u8.[0, 255, 51, 102, 0, 0], "VEC2", 3);
        add_values(*sample, u8.[51, 255, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0], "VEC4", 3);
        add_values(*sample, u16.[0, 65535, 13107, 0, 0, 0], "VEC2", 3, ",'normalized':true");
        text := tprint("%1%2", it.extension, "'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{'POSITION':0,'TEXCOORD_0':1,'TEXCOORD_1':2,'COLOR_0':3}},{'attributes':{'POSITION':0,'TEXCOORD_0':4}}]}]");
        model := expect_model("quantized texture coordinates", glb(sample, text), 2);
        expect_floats(tprint("u16 texture coordinates with %", it.extension), model.meshes[0].texcoords, ..it.words);
        expect_floats(tprint("u8 texture coordinates with %", it.extension), model.meshes[0].texcoords2, ..it.bytes);
        expect_same(tprint("colors with %", it.extension), array_view(model.meshes[0].colors, 0, 4), 51, 255, 0, 255);
        expect_floats(tprint("normalized texture coordinates with %", it.extension), model.meshes[1].texcoords, 0, 1, 0.2, 0, 0, 0);
        free_model(model);
    }
}

check_indices :: () {
    sample: Sample;
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0, 9, 9, 9], "VEC3", 5);
    add_values(*sample, u8.[0, 1, 2, 0, 2, 3], "SCALAR", 6);
    add_values(*sample, u16.[0, 1, 2, 0, 2, 3, 1], "SCALAR", 7);
    add_values(*sample, u32.[3, 2, 0], "SCALAR", 3);
    model := expect_model("indices", glb(sample, #string END
        'nodes':[{'mesh':0}],
        'meshes':[{'primitives':[
            {'attributes':{'POSITION':0},'indices':1},
            {'attributes':{'POSITION':0},'indices':2},
            {'attributes':{'POSITION':0},'indices':3},
            {'attributes':{'POSITION':0}}]}]
    END), 4);
    expect_same("u8 indices", model.meshes[0].indices, 0, 1, 2, 0, 2, 3);
    expect_same("u16 indices with one too many", model.meshes[1].indices, 0, 1, 2, 0, 2, 3);
    expect_same("u32 indices", model.meshes[2].indices, 3, 2, 0);
    require(model.meshes[1].triangle_count == 2 && model.meshes[1].vertex_count == 5, "an indexed mesh lost its vertices");
    require(model.meshes[3].triangle_count == 1 && model.meshes[3].vertex_count == 3, "five loose vertices are not one triangle");
    expect_floats("loose vertices", model.meshes[3].vertices, 0, 0, 0, 1, 0, 0, 1, 1, 0);
    free_model(model);
}

check_layouts :: () {
    sample: Sample;
    mixed := add_view(*sample, as_bytes(float32.[99, 0, 0, 0, 0.5, 1, 99, 1, 0, 0, 0.25, 2, 99, 0, 1, 0, 0.75, 3]), ",'byteStride':24");
    add_accessor(*sample, tprint("'bufferView':%,'byteOffset':4,'componentType':5126,'count':3,'type':'VEC3'", mixed));
    add_accessor(*sample, tprint("'bufferView':%,'byteOffset':16,'componentType':5126,'count':3,'type':'VEC2'", mixed));
    places := add_view(*sample, as_bytes(u16.[0, 2]));
    corners := add_view(*sample, as_bytes(float32.[7, 8, 9, 4, 5, 6]));
    sparse := tprint("'sparse':{'count':2,'indices':{'bufferView':%,'componentType':5123},'values':{'bufferView':%}}", places, corners);
    add_accessor(*sample, tprint("'bufferView':%,'byteOffset':4,'componentType':5126,'count':3,'type':'VEC3',%", mixed, sparse));
    add_accessor(*sample, tprint("'componentType':5126,'count':3,'type':'VEC3',%", sparse));
    model := expect_model("layouts", glb(sample, #string END
        'nodes':[{'mesh':0}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'TEXCOORD_0':1}},{'attributes':{'POSITION':2}},{'attributes':{'POSITION':3}}]}]
    END), 3);
    expect_floats("interleaved positions", model.meshes[0].vertices, 0, 0, 0, 1, 0, 0, 0, 1, 0);
    expect_floats("interleaved texture coordinates", model.meshes[0].texcoords, 0.5, 1, 0.25, 2, 0.75, 3);
    expect_floats("sparse positions", model.meshes[1].vertices, 7, 8, 9, 1, 0, 0, 4, 5, 6);
    expect_floats("sparse positions over zeros", model.meshes[2].vertices, 7, 8, 9, 0, 0, 0, 4, 5, 6);
    free_model(model);
}

MATERIALS :: #string END
    'nodes':[{'mesh':0}],
    'meshes':[{'primitives':[
        {'attributes':{'POSITION':0},'material':1},
        {'attributes':{'POSITION':0}},
        {'attributes':{'POSITION':0},'material':0},
        {'attributes':{'POSITION':0},'material':2}]}],
    'materials':[
        {'pbrMetallicRoughness':{'baseColorFactor':[0.2,0.4,0.6,0.8],'metallicFactor':0.25,'roughnessFactor':0.75},'emissiveFactor':[1,1,1]},
        {'pbrMetallicRoughness':{'metallicFactor':0.25,'roughnessFactor':0.75,
            'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':1}},
            'normalTexture':{'index':2},'occlusionTexture':{'index':3},'emissiveTexture':{'index':0},'emissiveFactor':[1,0.2,0]},
        {'normalTexture':{'index':0}}]
END

expect_color :: (name: string, actual: Color, expected: Color) {
    require(actual == expected, "% is % instead of %", name, actual, expected);
}

check_materials :: () {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    textures := "'textures':[{'source':0},{'source':1},{'source':2},{'source':3}],'images':[{'uri':'a.png'},{'uri':'b.png'},{'uri':'c.png'},{'uri':'d.png'}]";
    bytes := glb(sample, tprint("%,%", MATERIALS, textures));
    model := expect_model("materials", bytes, 4);
    expect_same("the material numbers", model.mesh_material, 2, 0, 1, 3);
    require(model.materials.count == 4, "three materials and the default one are %", model.materials.count);
    using MaterialMapIndex;
    for index: s64.[0, 2, 3] expect_color(tprint("the color of material %", index), model.materials[index].maps[ALBEDO].color, WHITE);
    plain, pictured := model.materials[1].maps, model.materials[2].maps;
    expect_color("the base color", plain[ALBEDO].color, .{51, 102, 153, 204});
    require(plain[ROUGHNESS].value == 0 && plain[METALNESS].value == 0, "values without a picture differ from raylib");
    expect_color("the glow without a picture", plain[EMISSION].color, model.materials[0].maps[EMISSION].color);
    require(pictured[ROUGHNESS].value == 0.75 && pictured[METALNESS].value == 0.25, "roughness is % and metalness %",
        pictured[ROUGHNESS].value, pictured[METALNESS].value);
    expect_color("the glow", pictured[EMISSION].color, .{255, 51, 0, 255});
    free_model(model);
}

expect_picture :: (file: *mrknlib.Gltf_File, map: MaterialMapIndex, expected: ..Color) {
    for file.pictures if it.map == map {
        image, error := mrknlib.gltf_image(file, it);
        require(!error, "the picture for % is missing: %", map, error);
        for color, i: expected expect_color(tprint("pixel % for %", i, map), get_image_color(image, i, 0), color);
        require(image.width == expected.count && image.height == 1, "the picture for % is % by %", map, image.width, image.height);
        unload_image(image);
        return;
    }
    require(false, "there is no picture for %", map);
}

open_in_folder :: (file: *mrknlib.Gltf_File, name: string, bytes: [] u8) {
    error := mrknlib.open_gltf(file, bytes, in_folder(name));
    require(!error, "%: %", name, error);
}

check_pictures :: () {
    push_allocator(counting);
    RED :: Color.{250, 10, 20, 255};
    CLEAR :: Color.{40, 50, 60, 70};
    sample: Sample;
    {
        push_allocator(temp);
        add_values(*sample, TRIANGLE, "VEC3", 3);
        view := add_view(*sample, png(2, RED, CLEAR));
        written := save_file_data(in_folder("parts/rough metal.png"), png(2, .{1, 2, 3, 255}, .{4, 5, 6, 255}));
        require(written, "the fixture could not write into its folder");
        text := encode_data_base64(png(2, .{128, 129, 255, 255}, .{0, 1, 2, 255}));
        images := tprint("'images':[{'bufferView':%,'mimeType':'image/png'},{'uri':'./parts/none/../rough\%20metal.png'},{'uri':'data:image/png;base64,%'},{'uri':'gone.png'}]", view, text);
        textures := "'textures':[{'source':0},{'source':1},{'source':2},{'source':3}]";
        sample.text = tprint("%,%,%", MATERIALS, textures, images);
    }
    bytes := glb(sample, sample.text);
    file: mrknlib.Gltf_File;
    open_in_folder(*file, "model.glb", place_before_guard_page(bytes));
    require(file.pictures.count == 6, "% pictures instead of 6", file.pictures.count);
    for file.pictures require(it.material == 2, "a picture belongs to material %", it.material);
    using MaterialMapIndex;
    expect_picture(*file, ALBEDO, RED, CLEAR);
    expect_picture(*file, EMISSION, RED, CLEAR);
    expect_picture(*file, ROUGHNESS, .{2, 2, 2, 255}, .{5, 5, 5, 255});
    expect_picture(*file, METALNESS, .{3, 3, 3, 255}, .{6, 6, 6, 255});
    expect_picture(*file, NORMAL, .{128, 129, 255, 255}, .{0, 1, 2, 255});
    for file.pictures if it.map == OCCLUSION {
        image, error := mrknlib.gltf_image(*file, it);
        require(contains(error, "gone.png") && !image.data, "a missing picture gives the error \"%\"", error);
    }
    mrknlib.close_gltf(*file);
}

check_buffer_beside_the_model :: () {
    save_file_data(in_folder("three corners.bin"), as_bytes(TRIANGLE));
    TEXT :: #string END
        {'asset':{'version':'2.0','generator':'fixture'},'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
        'buffers':[{'uri':'%','byteLength':36}],'bufferViews':[{'buffer':0,'byteLength':36}],
        'accessors':[{'bufferView':0,'componentType':5126,'count':3,'type':'VEC3','min':[0,0,0],'max':[2,3,0]}]}
    END
    for uri: string.["three%20corners.bin", "data:application/octet-stream;base64,AAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAQEAAAAAA"] {
        model, error := model_from(cast([] u8) json(tprint(TEXT, uri)), in_folder("model.gltf"));
        require(!error, "a model with the buffer %: %", uri, error);
        expect_floats("corners from another file", model.meshes[0].vertices, ..TRIANGLE);
        free_model(model);
    }
    for uri: string.["../three.bin", "a/../../three.bin", "a\\\\..\\\\..\\\\three.bin", "%2e%2e/three.bin", "/three.bin", "C:/three.bin", "file:///C:/three.bin",
                     "//server/three.bin", "three.bin:stream", "NUL", "three.bin%00", ".. /three.bin"] {
        _, error := model_from(cast([] u8) json(tprint(TEXT, uri)), in_folder("model.gltf"));
        refused := contains(error, "outside the folder") || contains(error, "not a file beside");
        require(refused && begins_with(error, "buffers[0]"), "the buffer % gives the error \"%\"", uri, error);
    }
}

check_left_out_parts :: () {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    add_values(*sample, u8.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 1, 2], "SCALAR", 3);
    model := expect_model("parts to leave out", glb(sample, #string END
        'nodes':[{'mesh':0},{'mesh':0}],
        'meshes':[{'primitives':[
            {'attributes':{'POSITION':0},'mode':1},
            {'attributes':{'POSITION':0},'mode':5},
            {'attributes':{'NORMAL':0}},
            {'attributes':{'POSITION':0},'indices':1},
            {'attributes':{'POSITION':0,'TEXCOORD_0':2,'JOINTS_0':99,'_OWN':98},'mode':4}]}]
    END), 2);
    for model.meshes {
        expect_floats("the corners of the remaining part", it.vertices, ..TRIANGLE);
        require(!it.texcoords, "texture coordinates with one number were read");
    }
    require(messages.count == 3, "% warnings instead of 3: %", messages.count, messages);
    for messages require(begins_with(it, "sample.glb: "), "a warning does not name the file: %", it);
    forget_messages();
    free_model(model);
}

check_ignored_texture_settings :: () {
    MOVED :: "KHR_texture_transform is ignored";
    SECOND_SET :: "first set of texture coordinates";
    Case :: struct {
        settings: string;
        warning: string;
    }
    for Case.[.{"'texCoord':0", ""},
              .{"'extensions':{'KHR_texture_transform':{'offset':[0.5,0],'scale':[2,2]}}", MOVED},
              .{"'texCoord':1", SECOND_SET}] {
        sample: Sample;
        add_values(*sample, TRIANGLE, "VEC3", 3);
        model := expect_model(it.settings, glb(sample, tprint(#string END
            'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{'POSITION':0},'material':0}]}],
            'materials':[{'pbrMetallicRoughness':{'baseColorTexture':{'index':0,%}}}],'textures':[{'source':0}],'images':[{'uri':'a.png'}]
        END, it.settings)), 1);
        expected := ifx it.warning then 1 else 0;
        require(messages.count == expected, "% gives % warnings instead of %: %", it.settings, messages.count, expected, messages);
        for message: messages require(contains(message, it.warning), "% gives the warning \"%\"", it.settings, message);
        forget_messages();
        free_model(model);
    }
}

HEALTHY :: #string END
{'asset':{'version':'2.0'},
'nodes':[{'mesh':0,'children':[1]},{'translation':[0,0,1]}],
'meshes':[{'primitives':[{'attributes':{'POSITION':0},'indices':1}]}],
'materials':[{'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}}],
'textures':[{'source':0}],'images':[{'uri':'a.png'}],
'buffers':[{'byteLength':54,'uri':'data:application/octet-stream;base64,AAAAAAAAAAAAAAAAAAAAQAAAAAAAAAAAAAAAAAAAQEAAAAAAAAABAAIAAQAAAAAAAAAAAAAA'}],
'bufferViews':[{'buffer':0,'byteLength':36},{'buffer':0,'byteOffset':36,'byteLength':18}],
'accessors':[{'bufferView':0,'componentType':5126,'count':3,'type':'VEC3'},{'bufferView':1,'componentType':5123,'count':3,'type':'SCALAR'},
    {'bufferView':0,'componentType':5126,'count':2,'type':'VEC3'}]}
END

DAMAGES :: Damage.[
    .{"'2.0'", "'1.0'", "version"},
    .{"{'version':'2.0'}", "{}", "version"},
    .{"'nodes':[{'mesh':0", "'nodes':[{'mesh':1", "nodes[0] uses the mesh 1"},
    .{"'nodes':[{'mesh':0", "'nodes':[{'mesh':9223372036854775807", "nodes[0] uses the mesh"},
    .{"'nodes':[{'mesh':0", "'nodes':[{'mesh':-2", "nodes[0] uses the mesh -2"},
    .{"'children':[1]", "'children':[2]", "nodes[0] has the child 2"},
    .{"'children':[1]", "'children':[1,1]", "nodes[1] is a child more than once"},
    .{"'translation':[0,0,1]", "'children':[0]", "children of themselves"},
    .{"'translation':[0,0,1]", "'children':[1]", "nodes[1] is a child more than once"},
    .{"'translation':[0,0,1]", "'translation':[0,0]", "nodes[1].translation"},
    .{"'translation':[0,0,1]", "'matrix':[1,2,3]", "nodes[1].matrix"},
    .{"'POSITION':0", "'POSITION':3", "meshes[0].primitives[0]: It uses the accessor 3"},
    .{"'POSITION':0", "'POSITION':0,'NORMAL':-7", "accessor -7"},
    .{"'POSITION':0", "'POSITION':0,'NORMAL':2", "accessors[2] has 2 elements where 3 are needed"},
    .{"'indices':1", "'indices':3", "accessor 3"},
    .{"'indices':1", "'indices':0", "indices"},
    .{"'indices':1", "'indices':1,'material':1", "material 1"},
    .{"'indices':1", "'indices':1,'material':-2", "material -2"},
    .{"'indices':1", "'extensions':{'KHR_draco_mesh_compression':{'bufferView':0}}", "Draco"},
    .{"{'index':0}", "{'index':1}", "materials[0] uses the texture 1"},
    .{"{'index':0}", "{}", "materials[0] uses the texture -1"},
    .{"'source':0", "'source':1", "textures[0] uses the image 1"},
    .{"'byteLength':54", "'byteLength':40", "bufferViews[1] reaches past the end of buffers[0]"},
    .{"'byteLength':54", "'byteLength':4294967296", "buffers[0].byteLength"},
    .{"'byteLength':54,'uri'", "'byteLength':54,'other'", "bufferViews[0] reaches past the end of buffers[0]"},
    .{"octet-stream;base64,", "octet-stream,", "Base64"},
    .{"octet-stream;base64,", "octet-stream;base64,*", "Base64"},
    .{"data:application/octet-stream;base64,", "http://example.com/", "buffers[0]"},
    .{"[{'buffer':0,'byteLength':36}", "[{'buffer':1,'byteLength':36}", "bufferViews[0] uses the buffer 1"},
    .{"[{'buffer':0,'byteLength':36}", "[{'byteLength':36}", "bufferViews[0] uses the buffer -1"},
    .{"[{'buffer':0,'byteLength':36}", "[{'buffer':0,'byteLength':35}", "accessors[0]: It reaches past the end of bufferViews[0]"},
    .{"[{'buffer':0,'byteLength':36}", "[{'buffer':0,'byteLength':36,'byteStride':4294967295}", "accessors[0]: It reaches past"},
    .{"[{'buffer':0,'byteLength':36}", "[{'buffer':0,'byteOffset':4294967295,'byteLength':4294967295}", "bufferViews[0] reaches past"},
    .{"[{'buffer':0,'byteLength':36}", "[{'buffer':0,'byteLength':99,'extensions':{'EXT_meshopt_compression':{}}}", "Meshopt"},
    .{"'accessors':[{'bufferView':0", "'accessors':[{'bufferView':2", "buffer view 2"},
    .{"'accessors':[{'bufferView':0", "'accessors':[{'bufferView':0,'byteOffset':4", "accessors[0]: It reaches past"},
    .{"'accessors':[{'bufferView':0", "'accessors':[{'bufferView':0,'byteOffset':4294967295", "accessors[0]: It reaches past"},
    .{"5126,'count':3", "5126,'count':4", "accessors[0]: It reaches past"},
    .{"5126,'count':3", "5126,'count':4294967295", "accessors[0]"},
    .{"5126,'count':3", "5126,'count':-1", "accessors[0].count"},
    .{"5126,'count':3", "5126,'count':2", "points to the vertex 2"},
    .{"5126,'count':3", "5125,'count':3,'sparse':{'count':4294967295,'indices':{'bufferView':1,'componentType':5123},'values':{'bufferView':0}}", "accessors[0]"},
    .{"5126,'count':3", "5126,'count':3,'sparse':{'count':1,'indices':{'bufferView':1,'componentType':5126},'values':{'bufferView':0}}", "sparse indices"},
    .{"5126,'count':3", "5126,'count':1,'sparse':{'count':2,'indices':{'bufferView':1,'componentType':5123},'values':{'bufferView':0}}", "sparse index points past"},
    .{"5126,'count':3", "5127,'count':3", "component type 5127"},
    .{"3,'type':'VEC3'", "3,'type':'VEC2'", "positions are not VEC3"},
    .{"3,'type':'VEC3'", "3,'type':3", "accessors[0].type"},
    .{"5123,'count':3", "5122,'count':3", "indices"},
    .{"{'bufferView':0,'componentType':5126,'count':3", "{'componentType':5126,'count':268435456", "1 GiB"},
    .{"AAAAAAAAAAAAAAAAAAAAQ", "AADAfwAAAAAAAAAAAAAAQ", "accessors[0]: Element 0 is not a finite number"},
    .{"AAAAAAAAAAAAAAAAAAAAQ", "AAAAAAAAAAAAAIB/AAAAQ", "accessors[0]: Element 0 is not a finite number"},
    .{"'indices':1", "'indices':1,'mode':1", "no mesh made of triangles"},
    .{"'nodes':[{'mesh':0,", "'nodes':[{", "no mesh made of triangles"},
];

expect_failure :: (name: string, bytes: [] u8, reason: string) {
    before := live_allocations;
    largest_request = 0;
    model, error := model_from(place_before_guard_page(bytes));
    require(contains(error, reason), "% gave the error \"%\" without \"%\"", name, error, reason);
    require(!model.meshes && !model.materials, "% gave an error and a model", name);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
    require(largest_request < 1 << 20, "% allocated % bytes before it failed", name, largest_request);
}

check_damaged_text :: () {
    healthy := json(HEALTHY);
    model, error := model_from(cast([] u8) healthy);
    require(!error && model.meshes.count == 1, "the healthy text failed: %", error);
    expect_same("the healthy indices", model.meshes[0].indices, 0, 1, 2);
    free_model(model);
    for DAMAGES {
        damaged, places := replace(healthy, json(it.healthy), json(it.damaged),, allocator = temp);
        require(places == 1, "\"%\" is there % times", it.healthy, places);
        expect_failure(it.damaged, cast([] u8) damaged, it.reason);
    }
    text := trim(healthy);
    for 0..text.count - 1 expect_failure(tprint("text cut to % bytes", it), array_view(cast([] u8) text, 0, it), "glTF text is not valid");

    deep: String_Builder;
    for 1..20000 append(*deep, "[");
    expect_failure("deep nesting", cast([] u8) builder_to_string(*deep), "glTF text is not valid");
}

damage_sample :: () -> [] u8 {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    add_values(*sample, u16.[0, 1, 2], "SCALAR", 3);
    places := add_view(*sample, as_bytes(u8.[1]));
    add_accessor(*sample, tprint("'bufferView':0,'componentType':5126,'count':3,'type':'VEC3','sparse':{'count':1,'indices':{'bufferView':%,'componentType':5121},'values':{'bufferView':0}}", places));
    add_values(*sample, u8.[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], "VEC4", 3);
    text := "'nodes':[{'mesh':0},{'scale':[-1,2,1],'children':[0]}],'meshes':[{'primitives':[{'attributes':{'POSITION':2,'NORMAL':0,'COLOR_0':3},'indices':1}]}]";
    return glb(sample, text);
}

check_damaged_glb :: () {
    healthy := NewArray(damage_sample().count, u8, allocator = context.default_allocator);
    defer array_free(healthy,, allocator = context.default_allocator);
    memcpy(healthy.data, damage_sample().data, healthy.count);
    free_model(expect_model("the healthy GLB", healthy, 1));

    for 1..healthy.count - 1 {
        reason := ifx it < 4 then "glTF text is not valid" else ifx it < 12 then "cut off" else "GLB header promises";
        expect_failure(tprint("a GLB cut to % bytes", it), array_view(healthy, 0, it), reason);
        reset_temporary_storage();
        forget_messages();
    }

    long_chunk := place_before_guard_page(healthy);
    long_chunk[12 + 8 + number_in(healthy, 12)] += 4;
    _, error := model_from(long_chunk);
    require(contains(error, "GLB chunk") && contains(error, "past the end"), "a chunk that is too long gave the error \"%\"", error);

    accepted, refused: s64;
    for index: 0..healthy.count - 1 for bit: 0..7 {
        damaged := place_before_guard_page(healthy);
        damaged[index] ^= cast(u8) (1 << bit);
        before := live_allocations;
        model, error := model_from(damaged);
        if error refused += 1;
        else {
            accepted += 1;
            for model.meshes for vertex: it.indices require(vertex < it.vertex_count, "byte % gave an index past the last vertex", index);
            free_model(model);
        }
        require(live_allocations == before, "a GLB with byte % damaged left memory behind", index);
        reset_temporary_storage();
        forget_messages();
    }
    print("% changed bits refused, % still a model\n", refused, accepted);
}

check_many_uses :: () {
    sample: Sample;
    add_accessor(*sample, "'componentType':5126,'count':4000000,'type':'VEC3'");
    nodes: String_Builder;
    for 1..40 append(*nodes, ifx it > 1 then ",{'mesh':0}" else "{'mesh':0}");
    text := tprint("'nodes':[%],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}]", builder_to_string(*nodes));
    before := live_allocations;
    _, error := model_from(glb(sample, text));
    require(contains(error, "1 GiB") && live_allocations == before, "40 meshes of 48 MB gave the error \"%\"", error);
}

check_many_pictures :: () {
    push_allocator(counting);
    before := live_allocations;
    room_for_two: s64;
    sample: Sample;
    {
        push_allocator(temp);
        pixels := Color.[.{250, 10, 20, 255}, .{40, 50, 60, 70}];
        stored: [..] u8;
        array_add(*stored, ..png(2, ..pixels));
        array_resize(*stored, stored.count + 300000);
        room_for_two = 2 * (stored.count + size_of(type_of(pixels)) + mrknlib.TEXTURE_BYTES);
        view := add_view(*sample, stored);
        MATERIAL :: "{'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}}";
        sample.text = tprint("'materials':[%1,%1,%1,%1],'textures':[{'source':0}],'images':[{'bufferView':%2}]", MATERIAL, view);
    }
    file: mrknlib.Gltf_File;
    open_in_folder(*file, "model.glb", glb(sample, sample.text));
    file.allowance.picture_bytes = room_for_two;
    for file.pictures {
        image, error := mrknlib.gltf_image(*file, it);
        if it_index < 2 require(!error && image.data, "picture % that still fits gives the error \"%\"", it_index, error);
        else require(contains(error, "4 GiB") && !image.data, "picture % past the limit gives the error \"%\"", it_index, error);
        unload_image(image);
    }
    mrknlib.close_gltf(*file);
    require(live_allocations == before, "% allocations remain after pictures past the limit", live_allocations - before);
}

check_many_materials :: () {
    push_allocator(counting);
    ROOM_FOR_THE_MESH :: 1000;
    before := live_allocations;
    sample: Sample;
    {
        push_allocator(temp);
        add_values(*sample, TRIANGLE, "VEC3", 3);
        sample.text = tprint("%,'materials':[{},{},{},{}]", tprint(ONE_MESH, "'POSITION':0"));
    }
    file: mrknlib.Gltf_File;
    open_in_folder(*file, "model.glb", glb(sample, sample.text));
    file.allowance.bytes = ROOM_FOR_THE_MESH;
    model, error := mrknlib.gltf_model(*file);
    require(contains(error, "1 GiB") && !model.meshes && !model.materials, "materials past the limit give the error \"%\"", error);
    mrknlib.close_gltf(*file);
    require(live_allocations == before, "% allocations remain after materials past the limit", live_allocations - before);
}

check_repeated_buffer_file :: () {
    stored := NewArray(1 << 20, u8);
    memcpy(stored.data, TRIANGLE.data, size_of(type_of(TRIANGLE)));
    save_file_data(in_folder("large.bin"), stored);
    TEXT :: #string END
        {'asset':{'version':'2.0'},'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
        'buffers':[%],'bufferViews':[{'buffer':%,'byteLength':36}],'accessors':[{'bufferView':0,'componentType':5126,'count':3,'type':'VEC3'}]}
    END
    text := json(tprint(TEXT, repeated("{'uri':'large.bin','byteLength':36}", 1000), 999));
    start := cost_so_far();
    model, error := model_from(cast([] u8) text, in_folder("model.gltf"));
    require(!error, "a buffer file that is named 1000 times gives the error \"%\"", error);
    expect_floats("the corners from the last of 1000 buffers", model.meshes[0].vertices, ..TRIANGLE);
    free_model(model);
    expect_small_cost("a buffer file that is named 1000 times", start);

    for uri: string.["large.bin", tprint("data:application/octet-stream;base64,%", encode_data_base64(stored,, temp))] {
        text = json(tprint(TEXT, tprint("{'uri':'%','byteLength':36}", uri), 0));
        start = cost_so_far();
        _, error = model_from(cast([] u8) text, in_folder("model.gltf"), .{bytes = stored.count / 2});
        require(contains(error, "buffers[0]") && contains(error, "1 GiB"), "a buffer past the limit gives the error \"%\"", error);
        expect_small_cost("a buffer past the limit", start);
    }
}

check_many_sparse_values :: () {
    MANY :: 1 << 20;
    PARTS :: 1000;
    places, normals := NewArray(MANY, u32), NewArray(3 * MANY, float32);
    for 0..2 normals[3 * it] = 1;
    for rises: bool.[true, false] {
        for * places it.* = ifx rises then cast(u32) it_index;
        sample: Sample;
        add_values(*sample, TRIANGLE, "VEC3", 3);
        indices, values := add_view(*sample, as_bytes(places)), add_view(*sample, as_bytes(normals));
        add_accessor(*sample, tprint("'componentType':5126,'count':%1,'type':'VEC3','sparse':{'count':%1,'indices':{'bufferView':%2,'componentType':5125},'values':{'bufferView':%3}}", MANY, indices, values));
        bytes := glb(sample, tprint("'nodes':[{'mesh':0}],'meshes':[{'primitives':[%]}]", repeated("{'attributes':{'POSITION':0,'NORMAL':1}}", PARTS)));
        start := cost_so_far();
        model, error := model_from(bytes);
        if rises {
            require(!error && model.meshes.count == PARTS, "sparse values in 1000 parts give % meshes and the error \"%\"", model.meshes.count, error);
            expect_floats("the sparse normals of the last part", model.meshes[PARTS - 1].normals, 1, 0, 0, 1, 0, 0, 1, 0, 0);
            free_model(model);
        } else require(contains(error, "sparse indices do not rise"), "equal sparse indices give the error \"%\"", error);
        expect_small_cost("a million sparse values in 1000 parts", start);
    }
}

check_repeated_broken_picture :: () {
    push_allocator(counting);
    bytes: [] u8;
    {
        push_allocator(temp);
        sample: Sample;
        text := encode_data_base64(NewArray(NO_PICTURE_BYTES, u8));
        materials := repeated("{'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}}", 100);
        bytes = glb(sample, tprint("'materials':[%],'textures':[{'source':0}],'images':[{'uri':'data:image/png;base64,%'}]", materials, text));
    }
    file: mrknlib.Gltf_File;
    start := cost_so_far();
    open_in_folder(*file, "model.glb", bytes);
    require(file.pictures.count == 100, "100 materials use % pictures", file.pictures.count);
    for file.pictures {
        image, error := mrknlib.gltf_image(*file, it);
        require(contains(error, "do not start like a known image file") && !image.data, "use % of a broken picture gives the error \"%\"", it_index, error);
    }
    mrknlib.close_gltf(*file);
    expect_small_cost("a broken picture in 100 materials", start);
}

png_with_wrong_checksum :: (edge: s32) -> [] u8 {
    BEFORE_DATA :: 33;
    AFTER_DATA :: 4 + 12;
    put :: (bytes: [] u8, at: s64, value: u32) { for 0..3 bytes[at + it] = cast,trunc(u8) (value >> (24 - 8 * it)); }
    bytes := png(edge, ..NewArray(cast(s64) edge * edge, Color));
    chunk := array_view(bytes, BEFORE_DATA + 4, bytes.count - BEFORE_DATA - 4 - AFTER_DATA);
    chunk[chunk.count - 1] ^= 1;
    put(bytes, bytes.count - AFTER_DATA, compute_crc32(chunk));
    return bytes;
}

check_broken_picture_in_many_images :: () {
    EDGE :: 1000;
    USES :: 100;
    broken := png_with_wrong_checksum(EDGE);
    save_file_data(in_folder("broken.png"), broken);
    materials, textures: [..] string;
    for 0..USES - 1 {
        array_add(*materials, tprint("{'pbrMetallicRoughness':{'baseColorTexture':{'index':%}}}", it));
        array_add(*textures, tprint("{'source':%}", it));
    }
    for image_entry: string.["{'uri':'broken.png'}", "{'bufferView':0}"] {
        sample: Sample;
        add_view(*sample, broken);
        file: mrknlib.Gltf_File;
        open_in_folder(*file, "model.glb", glb(sample, tprint("'materials':[%],'textures':[%],'images':[%]", joined(materials), joined(textures), repeated(image_entry, USES))));
        after_first: s64;
        for file.pictures {
            image, error := mrknlib.gltf_image(*file, it,, counting);
            require(contains(error, "PNG") && !image.data, "image % with a broken picture gives the error \"%\"", it.image, error);
            if !it_index after_first = requested_bytes;
        }
        require(file.pictures.count == USES && requested_bytes - after_first < broken.count,
            "% of a broken picture ask for % bytes after the first of % uses", image_entry, requested_bytes - after_first, file.pictures.count);
        mrknlib.close_gltf(*file);
    }
}

check_good_picture_beside_broken :: () {
    broken := png_with_wrong_checksum(2);
    good := png(2, ..Color.[.{}, .{}, .{}, .{}]);
    require(broken.count == good.count, "the broken picture has % bytes and the good one %", broken.count, good.count);
    sample: Sample;
    add_view(*sample, broken);
    add_view(*sample, good);
    in_text := tprint("{'uri':'data:image/png;base64,%'},{'uri':'data:image/png;base64,%'}", encode_data_base64(broken,, temp), encode_data_base64(good,, temp));
    for images: string.["{'bufferView':0},{'bufferView':1}", in_text] {
        file: mrknlib.Gltf_File;
        open_in_folder(*file, "model.glb", glb(sample, tprint(#string END
            'materials':[{'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}},{'pbrMetallicRoughness':{'baseColorTexture':{'index':1}}}],
            'textures':[{'source':0},{'source':1}],'images':[%]
        END, images)));
        require(file.pictures.count == 2, "two materials use % pictures", file.pictures.count);
        for file.pictures {
            image, error := mrknlib.gltf_image(*file, it);
            is_expected := ifx it_index == 0 then contains(error, "PNG") else !error && image.width == 2;
            require(is_expected, "picture % of a broken and a good one is % pixels wide and gives the error \"%\"", it_index, image.width, error);
            unload_image(image);
        }
        mrknlib.close_gltf(*file);
    }
}

check_many_broken_pictures :: () {
    EDGE :: 1000;
    SPELLINGS :: string.["broken.png", "./broken.png", "././broken.png", "./././broken.png"];
    broken := png_with_wrong_checksum(EDGE);
    save_file_data(in_folder("broken.png"), broken);
    materials, textures, images: [..] string;
    for SPELLINGS {
        array_add(*materials, tprint("{'pbrMetallicRoughness':{'baseColorTexture':{'index':%}}}", it_index));
        array_add(*textures, tprint("{'source':%}", it_index));
        array_add(*images, tprint("{'uri':'%'}", it));
    }
    file: mrknlib.Gltf_File;
    open_in_folder(*file, "model.glb", glb(.{}, tprint("'materials':[%],'textures':[%],'images':[%]", joined(materials), joined(textures), joined(images))));
    file.allowance.picture_bytes = 2 * (broken.count + EDGE * EDGE * size_of(Color) + mrknlib.TEXTURE_BYTES);
    for file.pictures {
        image, error := mrknlib.gltf_image(*file, it,, counting);
        reason := ifx it_index < 2 then "PNG" else "4 GiB";
        require(contains(error, reason) && !image.data, "broken picture % gives the error \"%\" without \"%\"", it_index, error, reason);
    }
    mrknlib.close_gltf(*file);
}

check_many_nodes :: () {
    TOO_MANY :: "more than 262,144 nodes";
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    with_nodes :: (sample: Sample, count: s64) -> [] u8 {
        return glb(sample, tprint("'nodes':[{'mesh':0},%],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}]", repeated("{}", count - 1)));
    }
    model, error := model_from(with_nodes(sample, 262144));
    require(!error, "262144 nodes give the error \"%\"", error);
    free_model(model);
    for count: s64.[262145, 3000000] {
        bytes := with_nodes(sample, count);
        start := cost_so_far();
        _, error = model_from(bytes);
        require(contains(error, TOO_MANY), "% nodes give the error \"%\"", count, error);
        expect_small_cost(tprint("% nodes", count), start);
    }
    joints := glb(sample, tprint("'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],'skins':[{'joints':[%]}]", repeated("0", 3000000)));
    start := cost_so_far();
    _, error = model_from(joints);
    require(contains(error, TOO_MANY), "3000000 joints give the error \"%\"", error);
    expect_small_cost("3000000 joints", start);

    for list: string.["textures", "accessors", "skins", "extensionsUsed"] {
        item := ifx list == "extensionsUsed" then "''" else "{}";
        text := json(tprint("{'asset':{'version':'2.0'},'%':[%]}", list, repeated(item, 100000)));
        requested_before := requested_bytes;
        _, error = model_from(cast([] u8) text, allowance = .{bytes = 1 << 20});
        require(contains(error, "1 GiB"), "100000 % give the error \"%\"", list, error);
        require(requested_bytes - requested_before < 2 << 20, "100000 % asked for % bytes", list, requested_bytes - requested_before);
    }
}

main :: () {
    heap := context.default_allocator;
    counting = .{count_allocations, *heap};
    context.allocator = temp;
    forget_messages();
    set_trace_log_callback(keep_message);
    make_folder("mrknlib-gltf");
    File.make_directory_if_it_does_not_exist(in_folder("parts"));

    check_triangle();
    check_nodes();
    check_component_types();
    check_quantized_texture_coordinates();
    check_indices();
    check_layouts();
    check_materials();
    check_pictures();
    check_buffer_beside_the_model();
    check_repeated_buffer_file();
    check_repeated_broken_picture();
    check_broken_picture_in_many_images();
    check_good_picture_beside_broken();
    check_many_broken_pictures();
    remove_folder();
    check_left_out_parts();
    check_ignored_texture_settings();
    check_many_uses();
    check_many_sparse_values();
    check_many_nodes();
    check_many_pictures();
    check_many_materials();
    check_damaged_text();
    check_damaged_glb();
    require(!live_allocations, "% allocations are left", live_allocations);
    print("PASS glTF models\n");
}
