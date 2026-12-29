#version 330

in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec3 vertexNormal;
in mat4 instanceTransform;
in vec4 instanceTint;

uniform mat4 mvp;
uniform mat4 matNormal;

out vec2 fragTexCoord;
out vec3 fragNormal;
flat out vec4 fragTint;

vec3 unit(vec3 v)
{
    float largest = max(max(abs(v.x), abs(v.y)), abs(v.z));
    return (largest > 0.0)? normalize(v/largest) : vec3(0.0);
}

void main()
{
    fragTexCoord = vertexTexCoord;
    fragNormal = mat3(matNormal)*transpose(inverse(mat3(instanceTransform)))*unit(vertexNormal);
    fragTint = instanceTint;
    gl_Position = mvp*instanceTransform*vec4(vertexPosition, 1.0);
}
