NAMES :: #string GLSL
#version 330
struct Light { float constant, linear, quadratic; vec3 point; float line; };
in vec2 fragTexCoord;
out vec4 finalColor;
uniform vec3 saturate;
uniform float frac;
uniform Light matrix;
vec4 mul(vec3 saturate, float rcp) { return vec4(saturate*rcp, 1.0); }
float lerp(float a, float b) { return a - b; }
void main() {
    int register = int(fragTexCoord.x*16.0);
    float Sample = lerp(matrix.line, frac);
    vec3 cbuffer = matrix.point;
    finalColor = mul(saturate, 0.5);
    if (register == 1) finalColor.rgb = vec3(matrix.constant, matrix.linear, matrix.quadratic);
    if (register == 2) finalColor.rgb = cbuffer;
    if (register == 3) finalColor.rgb = vec3(matrix.line, Sample, frac);
}
GLSL

NESTED :: #string GLSL
#version 330
struct Lamp { bool on; vec3 color; vec2 size; float power[2]; mat3 turn; };
struct Room { vec2 area; Lamp lamps[2]; ivec3 steps; float height; };
in vec2 fragTexCoord;
out vec4 finalColor;
uniform float first;
uniform Room rooms[2];
uniform vec2 last;
uniform Lamp started = Lamp(true, vec3(0.2, 0.4, 0.6), vec2(0.8, 0.0), float[2](0.0, 1.0), mat3(1.0));
void main() {
    int shown = int(fragTexCoord.x*16.0);
    vec3 color = vec3(0.0);
    if (shown == 0) color = vec3(first, last);
    if (shown == 1) color = vec3(rooms[0].area, rooms[0].height);
    if (shown == 2) color = rooms[1].lamps[0].color;
    if (shown == 3) color = rooms[1].lamps[1].color;
    if (shown == 4) color = vec3(rooms[0].lamps[1].size, rooms[0].lamps[1].power[1]);
    if (shown == 5) color = vec3(rooms[1].steps)/255.0;
    if (shown == 6) color = rooms[1].lamps[1].turn*vec3(1.0, 0.0, 0.0);
    if (shown == 7) color = rooms[1].lamps[1].turn[2];
    if (shown == 8) color = vec3(rooms[1].lamps[0].on, rooms[1].lamps[1].on, rooms[1].height);
    if (shown == 9) color = started.on ? started.color : vec3(0.0);
    if (shown == 10) color = vec3(started.size, started.power[1]);
    finalColor = vec4(color, 1.0);
}
GLSL

WRITES_MUCH :: #string GLSL
#version 330
struct Surface { vec3 normal; mat3 turn; vec2 places[2]; };
in vec3 vertexPosition;
in vec2 vertexTexCoord;
out Surface surface;
out vec4 unread[2];
flat out float smoothly;
out float first;
out vec3 color;
uniform mat4 mvp;
void main() {
    surface = Surface(vec3(0.0), mat3(0.0), vec2[2](vec2(0.0), vec2(0.0)));
    unread[0] = vec4(0.0);
    unread[1] = vec4(0.0);
    smoothly = vertexTexCoord.x;
    first = 1.0 - vertexTexCoord.x;
    color = vec3(0.8, 0.4, 0.2);
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL

READS_LITTLE :: #string GLSL
#version 330
in float smoothly;
flat in float first;
in vec3 color;
out vec4 finalColor;
void main() { finalColor = vec4(smoothly, first, color.g, 1.0); }
GLSL

NUMBERED :: #string GLSL
#version 330
in vec3 vertexPosition;
flat out vec3 numbers;
void main() {
    numbers = vec3(gl_VertexID, gl_InstanceID, 0)/255.0;
    gl_Position = vec4(vertexPosition.x + float(gl_InstanceID - 5), vertexPosition.y, 0.0, 1.0);
}
GLSL

SHOWS_NUMBERS :: #string GLSL
#version 330
flat in vec3 numbers;
out vec4 finalColor;
void main() { finalColor = vec4(numbers, 1.0); }
GLSL

COORDINATES :: #string GLSL
#version 330
out vec4 finalColor;
void main() { finalColor = vec4(gl_FragCoord.xy*10.0/255.0, dFdy(gl_FragCoord.y), 1.0); }
GLSL

NOT_A_NUMBER :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform float zero;
void main() {
    int asked = int(fragTexCoord.x*16.0);
    float quotient = zero/zero, root = sqrt(zero - 1.0), infinite = 1.0/zero;
    bool found = false;
    if (asked == 0) found = isnan(quotient);
    if (asked == 1) found = quotient != quotient;
    if (asked == 2) found = !(quotient < 1.0) && !(quotient >= 1.0);
    if (asked == 3) found = isnan(root);
    if (asked == 4) found = root != root;
    if (asked == 5) found = isnan(infinite - infinite);
    if (asked == 6) found = isinf(infinite) && !isnan(infinite);
    if (asked == 7) found = isnan(zero) || zero != zero;
    finalColor = vec4(vec3(found), 1.0);
}
GLSL

PARTLY_SET :: #string GLSL
#version 330
out vec4 finalColor;
uniform int place;
void main() {
    float parts[4];
    parts[place] = 0.8;
    finalColor = vec4(parts[place], parts[place]*0.5, parts[place + 1], 1.0);
}
GLSL

UNEVEN_LOOP :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform sampler2D texture0;
void main() {
    vec2 place = fragTexCoord;
    float height = 0.0; while (height < place.y) { height += 0.1; place.y -= LOOK_UP.r; }
    finalColor = vec4(place, 0.0, 1.0);
}
GLSL

WRITES_A_PART :: #string GLSL
#version 330
in vec4 fragColor;
out vec4 finalColor;
uniform int part;
void main() {
    vec4 color = fragColor;
    WRITING
    finalColor = color;
}
GLSL

NO_RETURN :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
float half_of(float x) {
    if (x > 0.5) return 0.5;
}
void main() { finalColor = vec4(half_of(fragTexCoord.x)); }
GLSL
