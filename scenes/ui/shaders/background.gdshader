shader_type canvas_item;

uniform float u_seed : hint_range(0.0, 1000000.0);
uniform sampler2D u_dist_field; // Texture format R8 or R16 containing distance
uniform vec3 u_color_low;
uniform vec3 u_color_high;
uniform vec3 u_color_dirt;
uniform float u_vignette_alpha : hint_range(0.0, 1.0) = 0.5;

float rand(vec2 co) {
    return fract(sin(dot(co.xy + vec2(u_seed, u_seed * 0.123), vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 uv) {
    vec2 i = floor(uv);
    vec2 f = fract(uv);
    float a = rand(i);
    float b = rand(i + vec2(1.0, 0.0));
    float c = rand(i + vec2(0.0, 1.0));
    float d = rand(i + vec2(1.0, 1.0));
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

void fragment() {
    vec2 uv = UV;
    
    // 1. Noise Procedural (3 octaves)
    float n = noise(uv * 12.0) * 0.5;
    n += noise(uv * 24.0) * 0.3;
    n += noise(uv * 48.0) * 0.2;
    
    vec3 base_color = mix(u_color_low, u_color_high, n);
    
    // 2. Dirt Transition (Distance Field)
    float dist = texture(u_dist_field, uv).r * 255.0; // Assuming normalized R8
    if (dist <= 3.0) {
        float blend = smoothstep(3.0, 0.0, dist) * 0.7;
        base_color = mix(base_color, u_color_dirt, blend);
    }
    
    // 3. Vignette
    float d = distance(uv, vec2(0.5, 0.5));
    float vignette = smoothstep(0.4, 0.8, d);
    base_color = mix(base_color, vec3(0.0), vignette * u_vignette_alpha);
    
    COLOR = vec4(base_color, 1.0);
}
