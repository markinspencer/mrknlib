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

void main()
{
    float light = ambient + intensity*max(dot(normalize(fragNormal), normalize(direction)), 0.0);
    vec3 color = texture(texture0, fragTexCoord).rgb*colDiffuse.rgb*fragTint.rgb;
    finalColor = vec4(color*min(light, 1.0), 1.0);
}
