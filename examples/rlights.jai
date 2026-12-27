MAX_LIGHTS :: 4;

LightType :: enum s32 {
    DIRECTIONAL :: 0;
    POINT;
}

Light :: struct {
    type: LightType;
    enabled: bool;
    position: Vector3;
    target: Vector3;
    color: Color;

    enabled_loc: s32;
    type_loc: s32;
    position_loc: s32;
    target_loc: s32;
    color_loc: s32;
}

lights_count := 0;

create_light :: (type: LightType, position: Vector3, target: Vector3, color: Color, shader: Shader) -> Light {
    light: Light;
    if lights_count >= MAX_LIGHTS return light;

    light.enabled = true;
    light.type = type;
    light.position = position;
    light.target = target;
    light.color = color;

    light.enabled_loc = get_shader_location(shader, tprint("lights[%].enabled", lights_count));
    light.type_loc = get_shader_location(shader, tprint("lights[%].type", lights_count));
    light.position_loc = get_shader_location(shader, tprint("lights[%].position", lights_count));
    light.target_loc = get_shader_location(shader, tprint("lights[%].target", lights_count));
    light.color_loc = get_shader_location(shader, tprint("lights[%].color", lights_count));

    update_light_values(shader, light);
    lights_count += 1;
    return light;
}

update_light_values :: (shader: Shader, light: Light) {
    enabled := cast(s32) light.enabled;
    color := color_normalize(light.color);
    set_shader_value(shader, light.enabled_loc, *enabled, .INT);
    set_shader_value(shader, light.type_loc, *light.type, .INT);
    set_shader_value(shader, light.position_loc, *light.position, .VEC3);
    set_shader_value(shader, light.target_loc, *light.target, .VEC3);
    set_shader_value(shader, light.color_loc, *color, .VEC4);
}
