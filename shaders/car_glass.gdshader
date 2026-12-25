shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Car windows: dark, with dust and dried runs on them, and cracked right across on a wreck.
// CUSTOM0 as in car_paint.gdshader; COLOR.rg is a car's own pair of random numbers.
#include "res://shaders/surface.gdshaderinc"

varying vec3 at;
varying vec3 up_n;
varying flat vec2 luck;
varying flat float how;

void vertex() {
	at = CUSTOM0.xyz;
	how = CUSTOM0.w;
	luck = COLOR.rg;
	up_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// A stone's star with rings round it, `d` from where it hit.
float star(vec2 d, float seed) {
	float r = length(d);
	float a = atan(d.y, d.x) / TAU + 0.5;
	float line = 0.0;
	float px = max(fwidth(d.x) + fwidth(d.y), 1e-5);
	float n = 13.0;
	for (float k = 0.0; k < 2.0; k++) {
		float s = floor(a * n);
		float ray = (s + 0.25 + 0.5 * hash(s + seed + k * 31.0)) / n;
		float bend = 0.0022 * sin(r * 31.0 + s * 3.0);
		float off = abs(a - ray + bend) * TAU * r;
		float reach = 0.18 + 0.75 * hash(s * 3.7 + seed + k);
		line = max(line, (1.0 - smoothstep(0.0012, 0.0012 + px, off)) * step(r, reach));
		n = 13.0 + 8.0;
	}
	for (float k = 1.0; k < 5.0; k++) {
		float s = floor(a * 13.0);
		float ring = k * k * 0.018 + 0.02 * hash(s + k * 7.0 + seed);
		line = max(line, (1.0 - smoothstep(0.0010, 0.0010 + px, abs(r - ring))) * step(0.35, hash(s * 1.3 + k + seed)));
	}
	return max(line, 1.0 - smoothstep(0.012, 0.03, r));
}

void fragment() {
	vec2 uv = abs(at.x) > 0.62 && at.z > -0.8 && at.z < 1.2 ? at.zy : at.xy;
	float big = texture(grime_noise, uv * 0.55 + luck).r;
	float fine = texture(grime_noise, uv * 3.1 + luck.yx).r;
	float run = texture(grime_noise, vec2(uv.x * 2.6, uv.y * 0.2) + luck).r;
	float dust = smoothstep(0.30, 0.85, big * 0.55 + fine * 0.25 + run * 0.30) * 0.75;
	dust = max(dust, smoothstep(1.02, 0.90, at.y) * 0.6 * fine);
	vec3 col = mix(vec3(0.010, 0.013, 0.013), vec3(0.075, 0.066, 0.053), dust);
	float a = mix(0.45, 0.86, dust);
	float rough = mix(0.07, 0.75, dust);
	if (how > 0.2) {
		float crack = star(at.xy - vec2(-0.34 + 0.2 * luck.x, 1.12), 3.0 + floor(luck.y * 50.0)) * step(at.z, -0.15);
		crack = max(crack, star(at.zy - vec2(0.72, 1.10), 11.0 + floor(luck.x * 50.0)) * step(0.62, abs(at.x)));
		col = mix(col, vec3(0.20, 0.22, 0.22), crack);
		a = max(a, crack * 0.85);
		rough = mix(rough, 0.6, crack);
	}
	ALBEDO = col;
	ALPHA = a;
	ROUGHNESS = rough;
	SPECULAR = mix(0.5, 0.2, dust);
}
