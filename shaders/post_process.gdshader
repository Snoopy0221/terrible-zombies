shader_type canvas_item;
// Full-screen finish over the 3D view (drawn under the HUD): a heavy
// vignette that also drains color at the edges, film grain that is stronger
// in the dark, chromatic aberration toward the edges, a faint lens
// distortion, and a slow, barely-there exposure breathing.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.62;
uniform float vignette_softness : hint_range(0.1, 1.5) = 0.85;
uniform float edge_desaturate : hint_range(0.0, 1.0) = 0.55;
// Fine and faint: per screen pixel, averaged from two hashes so it is soft,
// and only a touch stronger in the dark. Heavier grain reads as dots in fog.
uniform float grain_strength : hint_range(0.0, 0.3) = 0.018;
uniform float aberration : hint_range(0.0, 0.02) = 0.0035;
uniform float distortion : hint_range(-0.2, 0.2) = 0.035;
uniform float breathing : hint_range(0.0, 0.1) = 0.025;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	float r2 = dot(c, c);
	vec2 uv = 0.5 + c * (1.0 + distortion * r2);
	vec2 shift = c * aberration * r2 * 4.0;
	vec3 col;
	col.r = texture(screen, uv + shift).r;
	col.g = texture(screen, uv).g;
	col.b = texture(screen, uv - shift * 1.3).b;

	float v = smoothstep(0.8, 0.8 - vignette_softness, length(c * vec2(1.0, 0.8)) * 1.3);
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(luma), col, mix(1.0 - edge_desaturate, 1.0, v));
	col *= mix(1.0 - vignette_strength, 1.0, v);
	col *= 1.0 + breathing * sin(TIME * 0.7) * sin(TIME * 0.31);

	vec2 px = FRAGCOORD.xy + fract(TIME * 7.13) * 97.0;
	float g = (hash(px) + hash(px + 31.7)) * 0.5 - 0.5;
	col += g * grain_strength * (1.0 - smoothstep(0.0, 0.6, luma) * 0.4);
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
