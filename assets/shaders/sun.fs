#version 330

in vec2 fragTexCoord;
in vec3 fragNormal;
flat in vec4 fragTint;

uniform sampler2D texture0;
uniform vec4 colDiffuse;
uniform vec3 direction = vec3(0.0, 0.0, 1.0);
uniform float intensity = 0.8;
uniform float ambient = 0.2;

out vec4 finalColor;

vec3 unit(vec3 v)
{
    float largest = max(max(abs(v.x), abs(v.y)), abs(v.z));
    return (largest > 0.0)? normalize(v/largest) : vec3(0.0);
}

void main()
{
    float light = ambient + intensity*max(dot(unit(fragNormal), unit(direction)), 0.0);
    vec3 color = texture(texture0, fragTexCoord).rgb*colDiffuse.rgb*fragTint.rgb;
    finalColor = vec4(color*min(light, 1.0), 1.0);
}
