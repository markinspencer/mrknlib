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

ONE_UNDERSCORE_APART :: #string GLSL
#version 330
struct Pair { float a, _a; };
in vec2 fragTexCoord;
out vec4 finalColor;
uniform float a, _a;
uniform Pair pair;
void main() { finalColor = fragTexCoord.x < 0.5 ? vec4(a, _a, 0.0, 1.0) : vec4(pair.a, pair._a, 1.0, 1.0); }
GLSL

NESTED :: #string GLSL
#version 330
struct Lamp { bool on; vec3 color; vec2 size; float power[2]; mat3 turn; };
struct Room { vec2 area; Lamp lamps[2]; float height; ivec3 steps; };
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

WRITES_MATRICES :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec2 vertexTexCoord;
out mat2x3 narrow;
out mat4x2 wide[2];
out float after;
out mat3 turn;
out vec2 fragTexCoord;
void main() {
    narrow = mat2x3(10, 20, 30, 40, 50, 60)/255.0;
    wide[0] = mat4x2(0.0);
    wide[1] = mat4x2(1, 2, 3, 4, 5, 6, 7, 8)/255.0;
    after = 70.0/255.0;
    turn = mat3(80, 81, 82, 90, 91, 92, 100, 101, 102)/255.0;
    fragTexCoord = vertexTexCoord;
    gl_Position = vec4(vertexPosition, 1.0);
}
GLSL

READS_MATRICES :: #string GLSL
#version 330
in mat2x3 narrow;
in mat4x2 wide[2];
in float after;
in mat3 turn;
in vec2 fragTexCoord;
out vec4 finalColor;
void main() {
    int shown = int(fragTexCoord.x*16.0);
    vec3 color = vec3(0.0);
    if (shown == 0) color = narrow[1];
    if (shown == 1) color = vec3(wide[1][3], after);
    if (shown >= 2 && shown < 5) color = turn[shown - 2];
    if (shown >= 5 && shown < 8) color.r = turn[1][shown - 5];
    finalColor = vec4(color, 1.0);
}
GLSL

WRITES_A_PAIR_OF_MATRICES :: #string GLSL
#version 330
in vec3 vertexPosition;
out mat2 pair[2];
out float after;
void main() {
    pair[0] = mat2(0.0);
    pair[1] = mat2(110, 111, 112, 113)/255.0;
    after = 70.0/255.0;
    gl_Position = vec4(vertexPosition, 1.0);
}
GLSL

READS_A_PART_OF_A_PAIR :: #string GLSL
#version 330
in mat2 pair[2];
in float after;
out vec4 finalColor;
void main() { finalColor = vec4(pair[1][1][int(gl_FragCoord.x)%2], after, 0.0, 1.0); }
GLSL

WRITES_LISTS_OF_LISTS :: #string GLSL
#version 450
in vec3 vertexPosition;
out mat2x3 grid[2][3];
out float steps[3][2];
out float after;
void main() {
    for (int i = 0; i < 2; i++) for (int j = 0; j < 3; j++) {
        float first = float(100*i + 20*j);
        grid[i][j] = mat2x3(vec3(0, 1, 2) + first, vec3(3, 4, 5) + first)/255.0;
        steps[j][i] = float(150 + 10*j + i)/255.0;
    }
    after = 70.0/255.0;
    gl_Position = vec4(vertexPosition, 1.0);
}
GLSL

READS_LISTS_OF_LISTS :: #string GLSL
#version 450
in mat2x3 grid[2][3];
in float steps[3][2];
in float after;
out vec4 finalColor;
void main() {
    int x = int(gl_FragCoord.x);
    finalColor = vec4(grid[x%2][x%3][(x/2)%2][(x/4)%3], steps[x%3][x%2], after, 1.0);
}
GLSL

READS_A_COLUMN :: #string GLSL
#version 330
in vec3 vertexPosition;
in mat4 instanceTransform;
flat out vec3 numbers;
void main() {
    numbers = instanceTransform[gl_VertexID].rgb;
    gl_Position = vec4(vertexPosition, 1.0);
}
GLSL

WRITES_A_STRUCT :: #string GLSL
#version 330
struct Surface { mat3 turn; float height; };
in vec3 vertexPosition;
out Surface surface;
void main() {
    surface = Surface(mat3(1.0), 0.5);
    gl_Position = vec4(vertexPosition, 1.0);
}
GLSL

READS_A_PART_OF_A_STRUCT :: #string GLSL
#version 330
struct Surface { mat3 turn; float height; };
in Surface surface;
out vec4 finalColor;
void main() { finalColor = vec4(surface.turn[1][int(gl_FragCoord.x)%3]); }
GLSL

WRITES_A_LIST_IN_A_STRUCT :: #string GLSL
#version 330
struct Surface { mat2 turns[2]; float height; };
in vec3 vertexPosition;
out Surface surface;
void main() {
    surface.turns[0] = mat2(1.0);
    surface.turns[1] = mat2(1.0);
    surface.height = 0.5;
    gl_Position = vec4(vertexPosition, 1.0);
}
GLSL

READS_A_PART_OF_A_LIST_IN_A_STRUCT :: #string GLSL
#version 330
struct Surface { mat2 turns[2]; float height; };
in Surface surface;
out vec4 finalColor;
void main() { finalColor = vec4(surface.turns[1][1][int(gl_FragCoord.x)%2]*surface.height); }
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

FAULTY :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform sampler2D texture0;
uniform int part;
void main() {
    float x = fragTexCoord.x;

    FAULT
    finalColor = vec4(x);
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
