shader_type canvas_item;
// Full-screen finish over the 3D view (drawn under the HUD): a vignette that
// pulls the eye to the middle, faint film grain, and a touch of chromatic
// aberration toward the edges.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.38;
uniform float vignette_softness : hint_range(0.1, 1.5) = 0.75;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;
uniform float aberration : hint_range(0.0, 0.01) = 0.0018;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 from_centre = uv - 0.5;
	float edge = dot(from_centre, from_centre);
	vec2 shift = from_centre * aberration * edge * 4.0;
	vec3 col;
	col.r = texture(screen, uv + shift).r;
	col.g = texture(screen, uv).g;
	col.b = texture(screen, uv - shift).b;
	float v = smoothstep(0.8, 0.8 - vignette_softness, length(from_centre * vec2(1.0, 0.85)) * 1.25);
	col *= mix(1.0 - vignette_strength, 1.0, v);
	float g = hash(uv * vec2(1920.0, 1080.0) + fract(TIME * 7.13) * 100.0) - 0.5;
	col += g * grain_strength * (1.0 - dot(col, vec3(0.333)) * 0.5);
	COLOR = vec4(col, 1.0);
}
