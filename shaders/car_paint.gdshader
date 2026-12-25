shader_type spatial;
render_mode cull_disabled;
// The cars' paintwork (scripts/dev/casino_cars.gd): colour, a dull shine, and what years in an
// abandoned garage did to it: dust lying on top, mud along the sills, rust from the edges in.
// The gaps round the doors, bonnet and boot are drawn here too. The vertices say:
//   COLOR.rgb  the paint (sRGB)
//   CUSTOM0    xyz: where on the car (m, x to its right, y up, -z ahead)
//              w: 0 parked, 0.25 the ambulance (no car's gaps), 0.5 wrecked, 1 burnt out
//              (plus up to 0.09 so no two are dirty alike)
#include "res://shaders/surface.gdshaderinc"

varying vec3 at;
varying vec3 up_n;
varying flat vec3 base;
varying flat float how;

void vertex() {
	at = CUSTOM0.xyz;
	how = CUSTOM0.w;
	up_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	base = to_linear(COLOR.rgb);
}

float gap(float d, float w) {
	float px = max(fwidth(d), 1e-5);
	return (1.0 - smoothstep(w, w + px, abs(d))) * min(1.0, w * 2.0 / px);
}

float between(float x, float a, float b) {
	return step(a, x) * step(x, b);
}

void fragment() {
	float seed = how * 37.0;
	float top = smoothstep(0.35, 0.8, abs(up_n.y));
	vec2 side_at = vec2(at.z + at.x * 0.6, at.y * 1.2);
	vec2 uv = mix(side_at, at.xz, step(0.5, top)) + seed;
	float big = texture(grime_noise, uv * 0.33).r;
	float mid = texture(grime_noise, uv * 1.1 + 0.4).r;
	float fine = texture(grime_noise, uv * 4.7 + 0.7).r;
	float streak = texture(grime_noise, vec2(side_at.x * 1.9 + seed, at.y * 0.16)).r;
	vec4 chips = texture(surface_color, vec3(uv * 0.8, 0.0));
	bool burnt = how > 0.95;

	vec3 col = base * (0.88 + 0.24 * mid) * mix(1.0, chips.g * 2.0, 0.5);
	float rough = 0.24 + 0.22 * mid + (chips.a - 0.5) * 0.6;
	float shine = 0.5;

	// Rust: eats in from the hem, round the arches and in blisters; more on the wrecks.
	float bad = how > 0.45 ? 0.16 : 0.0;
	float arch = 1.0;
	if (how < 0.2 || how > 0.3) {
		arch = min(length(at.zy - vec2(-1.38, 0.33)), length(at.zy - vec2(1.38, 0.33))) - 0.405;
	}
	float edge = max(smoothstep(0.42, 0.20, at.y), smoothstep(0.10, 0.0, arch) * 0.9);
	float eaten = big * 0.35 + mid * 0.35 + fine * 0.3 + edge * 0.24 + bad;
	float rust = smoothstep(0.76, 0.80, eaten);
	float stain = smoothstep(0.64, 0.80, eaten) * 0.55;
	vec3 rusty = mix(vec3(0.055, 0.020, 0.009), vec3(0.17, 0.062, 0.020), fine);
	col = mix(col, col * vec3(0.55, 0.36, 0.25), stain * (1.0 - top * 0.5));
	col = mix(col, rusty, rust);
	rough = mix(rough, 0.95, rust);

	// Dust where it can lie, wiped and rained thin in places; grey runs down the sides; mud low down.
	float lie = smoothstep(0.30, 0.95, up_n.y) * smoothstep(0.15, 0.62, big * 0.5 + mid * 0.5);
	float runs = (1.0 - top) * smoothstep(0.45, 0.8, streak) * 0.40;
	float mud = smoothstep(0.62, 0.20, at.y + (mid - 0.5) * 0.35) * 0.75;
	float dust = clamp(max(lie * 0.62, max(runs, mud)) + 0.12, 0.0, 0.9);
	col = mix(col, vec3(0.085, 0.072, 0.056) * (0.75 + 0.5 * fine), dust * 0.85);
	rough = mix(rough, 0.92, dust);
	shine = mix(shine, 0.25, max(dust, rust));

	if (burnt) {
		float ash = smoothstep(0.15, 0.95, big * 0.5 + mid * 0.5) * (0.30 + 0.45 * top);
		col = mix(vec3(0.012, 0.010, 0.009), vec3(0.075, 0.070, 0.064), ash);
		col = mix(col, rusty * vec3(0.55, 0.6, 0.7), smoothstep(0.40, 0.85, big * 0.3 + mid * 0.3 + fine * 0.4) * 0.45);
		rough = 0.96;
		shine = 0.2;
	}

	// The gaps between its panels.
	if (how < 0.2 || how > 0.3) {
		float x = abs(at.x);
		float line = 0.0;
		if (top < 0.6 && at.y < 0.93 && x > 0.6) {
			float doors = between(at.z, -0.62, 1.02) * between(at.y, 0.27, 0.93);
			line = max(line, doors * max(gap(at.z + 0.62, 0.0028), gap(at.z - 0.26, 0.0028)));
			line = max(line, between(at.y, 0.60, 0.93) * gap(at.z - 1.02, 0.0028) * doors);
			line = max(line, between(at.y, 0.27, 0.60) * gap(at.z - 0.93 - (at.y - 0.27) * 0.27, 0.0028));
			line = max(line, between(at.z, -0.62, 0.93) * gap(at.y - 0.275, 0.0028));
			// The filler's flap, on one side.
			vec2 d = abs(at.zy - vec2(1.92, 0.70)) - vec2(0.06, 0.05);
			line = max(line, step(0.0, at.x) * gap(max(d.x, d.y), 0.002));
		}
		if (at.y > 0.76 && at.y < 0.97) {
			line = max(line, between(at.z, -2.10, -1.03) * gap(x - 0.735, 0.003));
			line = max(line, step(x, 0.735) * gap(at.z + 1.03, 0.003));
			line = max(line, between(at.z, 1.52, 2.11) * gap(x - 0.70, 0.003));
			line = max(line, step(x, 0.70) * gap(at.z - 1.52, 0.003));
		}
		col *= 1.0 - 0.92 * line;
		rough = mix(rough, 1.0, line);
	}
	if (!FRONT_FACING) {
		col = vec3(0.012, 0.011, 0.010);
		rough = 0.95;
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	SPECULAR = shine;
	METALLIC = 0.0;
}
