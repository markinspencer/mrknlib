#scope_module

M3d_Picture :: struct {
    name: string;
    uses: [..] M3d_Picture_Use;
}

M3d_Picture_Use :: struct {
    material: s64;
    map: MaterialMapIndex;
}

find_m3d_materials :: (file: *M3d_File) -> error: string {
    repeated: s64;
    first_repeated: string;
    for file.parts if it.name == "MTRL" {
        reader := M3d_Reader.{rest = it.content};
        name, error := read_m3d_name(file, *reader);
        if !error && reader.cut error = cut_off("MTRL");
        if !error error = spend(*file.allowance, MATERIAL_BYTES);
        if error return error;
        if table_contains(*file.material_numbers, name) {
            if !repeated first_repeated = name;
            repeated += 1;
            continue;
        }
        array_add(*file.materials, reader);
        table_add(*file.material_numbers, name, xx file.materials.count);
    }
    if repeated logging.warn("%: % materials have the name of an earlier one and are left out. The first is \"%\".", file.name, repeated, shortened(first_repeated));
    return "";
}

add_m3d_materials :: (file: *M3d_File, model: *Model) -> error: string {
    error := spend(*file.allowance, MATERIAL_BYTES);
    if error return error;
    model.materials = NewArray(file.materials.count + 1, Material);
    for * model.materials it.* = load_material_default();
    unfinished: s64;
    first_unknown: u8;
    for * file.materials {
        number := it_index + 1;
        names: [MAPS_OF_A_MATERIAL] string;
        unknown_property:, error = read_material(file, it, model.materials[number].maps, names);
        if error return tprint("materials[%]: %", number, error);
        if unknown_property {
            if !unfinished first_unknown = unknown_property;
            unfinished += 1;
        }
        for names if it use_picture(file, it, .{number, xx it_index});
    }
    if unfinished logging.warn("%: % materials have an unknown property. The first is the property %. The rest of these materials is left out.", file.name, unfinished, first_unknown);
    return "";
}

show_m3d_pictures :: (file: *M3d_File, materials: [] Material) {
    for picture: file.pictures {
        missing := show_picture(file, picture, materials);
        if missing logging.warn("%: The picture \"%\" is left out. %", file.name, shortened(picture.name), missing);
        if file.allowance.picture_bytes >= 0 continue;
        rest := file.pictures.count - it_index - 1;
        if rest logging.warn("%: % more pictures are left out too.", file.name, rest);
        return;
    }
}

m3d_image :: (file: *M3d_File, name: string) -> Image, error: string {
    image: Image;
    error := spend_on_pictures(*file.allowance, TEXTURE_BYTES);
    if error return image, error;
    stored, bytes := table_find(*file.stored_pictures, name);
    if stored image, error = decode_picture(*file.allowance, bytes);
    else image, error = picture_beside(*file.allowance, file.name, file_name_of_picture(file, name));
    return image, error;
}

#scope_file

#import "Basic";
#import "Hash_Table";
Math :: #import "Math";
String :: #import "String";

MAPS_OF_A_MATERIAL :: 12;

DIFFUSE_COLOR      :: 0;
AMBIENT_COLOR      :: 1;
SPECULAR_COLOR     :: 2;
SPECULAR_POWER     :: 3;
EMISSION_COLOR     :: 4;
TRANSMISSION_COLOR :: 5;
BUMP_STRENGTH      :: 6;
OPACITY            :: 7;
LIGHT_MODEL        :: 8;
ROUGHNESS          :: 64;
METALNESS          :: 65;
SHEEN              :: 66;
REFRACTION         :: 67;
THICKNESS          :: 68;
PICTURE_OF         :: 128;

read_material :: (file: *M3d_File, reader: *M3d_Reader, maps: [] MaterialMap, names: [] string) -> unknown_property: u8, error: string {
    while reader.rest {
        property := read_m3d(reader, u8);
        error: string;
        if property == {
            case DIFFUSE_COLOR;  maps[MaterialMapIndex.DIFFUSE].color, error = read_m3d_color(file, reader);
            case SPECULAR_COLOR; maps[MaterialMapIndex.SPECULAR].color, error = read_m3d_color(file, reader);
            case EMISSION_COLOR; maps[MaterialMapIndex.EMISSION].color, error = read_m3d_color(file, reader);
            case AMBIENT_COLOR; #through;
            case TRANSMISSION_COLOR; _, error = read_m3d_color(file, reader);

            case SPECULAR_POWER; maps[MaterialMapIndex.SPECULAR].value, error = read_number(reader);
            case METALNESS;      maps[MaterialMapIndex.METALNESS].value, error = read_number(reader);
            case ROUGHNESS;      maps[MaterialMapIndex.ROUGHNESS].value, error = read_number(reader);
            case SHEEN;
                maps[MaterialMapIndex.NORMAL].color = WHITE;
                maps[MaterialMapIndex.NORMAL].value, error = read_number(reader);
            case BUMP_STRENGTH; #through;
            case OPACITY; #through;
            case REFRACTION; #through;
            case THICKNESS; _, error = read_number(reader);
            case LIGHT_MODEL; read_m3d(reader, u8);

            case PICTURE_OF + DIFFUSE_COLOR;  names[MaterialMapIndex.DIFFUSE], error = read_m3d_name(file, reader);
            case PICTURE_OF + AMBIENT_COLOR;  names[MaterialMapIndex.OCCLUSION], error = read_m3d_name(file, reader);
            case PICTURE_OF + SPECULAR_COLOR; names[MaterialMapIndex.SPECULAR], error = read_m3d_name(file, reader);
            case PICTURE_OF + EMISSION_COLOR; names[MaterialMapIndex.EMISSION], error = read_m3d_name(file, reader);
            case PICTURE_OF + BUMP_STRENGTH;  names[MaterialMapIndex.NORMAL], error = read_m3d_name(file, reader);
            case PICTURE_OF + METALNESS;      names[MaterialMapIndex.ROUGHNESS], error = read_m3d_name(file, reader);
            case;
                if property < PICTURE_OF return property, "";
                _, error = read_m3d_name(file, reader);
        }
        if reader.cut return 0, cut_off("MTRL");
        if error return 0, error;
    }
    return 0, "";
}

read_number :: (reader: *M3d_Reader) -> float32, error: string {
    number := read_m3d(reader, float32);
    return number, ifx Math.is_finite(number) then "" else "It has a value that is not a finite number.";
}

use_picture :: (file: *M3d_File, name: string, use: M3d_Picture_Use) {
    number, is_new := find_or_add(*file.picture_numbers, name);
    if is_new {
        number.* = file.pictures.count;
        array_add(*file.pictures, .{name = name, uses = [..] M3d_Picture_Use.{allocator = m3d_pool(file)}});
    }
    array_add(*file.pictures[number.*].uses, use);
}

file_name_of_picture :: (file: *M3d_File, name: string) -> string {
    SHORTEST_WITH_ENDING :: 5;
    has_ending := name.count >= SHORTEST_WITH_ENDING && name[name.count - 4] == #char ".";
    if has_ending return name;
    with_ending := tprint("%.png", name);
    return ifx is_file_beside(file.name, with_ending) then with_ending else name;
}

show_picture :: (file: *M3d_File, picture: M3d_Picture, materials: [] Material) -> error: string {
    image, error := m3d_image(file, picture.name);
    defer unload_image(image);
    texture_bytes := cast(s64) image.width * image.height * size_of(Color) + TEXTURE_BYTES;
    for picture.uses {
        if it_index error = spend_on_pictures(*file.allowance, texture_bytes);
        if error return error;
        texture, refused := upload_image(image);
        if refused return refused;
        materials[it.material].maps[it.map].texture = texture;
    }
    return "";
}

shortened :: (name: string) -> string {
    MOST_BYTES :: 100;
    if name.count <= MOST_BYTES return name;
    end := MOST_BYTES;
    while end && (name[end] & 0xC0) == 0x80 end -= 1;
    return tprint("%...", String.slice(name, 0, end));
}
