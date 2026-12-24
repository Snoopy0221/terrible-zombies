shader_type spatial;
// Still, dirty water in a round basin (the fountain, the hotel's pool and tub), solid to the
// renderer, so the room is mirrored in it like in anything polished: ripples crossing, a drip's
// rings now and then, the bottom and the coins on it seen bent and dimmer the deeper the look
// goes, scum round the rim. The vertices say:
//   COLOR.rgb  what the water itself looks like where it's too deep to see through (sRGB)
//   CUSTOM0    xyz: where in the basin (m, y = 0 at the surface), w: the basin's radius
#include "res://shaders/surface.gdshaderinc"

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float deep = 0.38;        // m to the bottom
uniform float coins : hint_range(0.0, 1.0) = 0.16;   // how many of the places for one have one
uniform float scummy : hint_range(0.0, 1.0) = 0.7;

varying vec3 at;
varying vec3 world_at;
varying flat vec3 murk;
varying flat float wide;

void vertex() {
	at = CUSTOM0.xyz;
	wide = CUSTOM0.w;
	murk = to_linear(COLOR.rgb);
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// The slope of a drip's rings running outwards.
vec2 drip(vec2 p, float period, float seed) {
	float t = TIME / period + seed;
	vec2 c = (hash2(vec2(floor(t), seed * 17.0)) - 0.5) * wide * 1.1;
	float age = fract(t) * period;
	vec2 d = p - c;
	float r = max(length(d), 0.001);
	float x = r - age * 0.32;
	float h = cos(x * 70.0) * exp(-x * x * 90.0) * exp(-age * 0.9) * smoothstep(0.0, 0.15, age);
	return d / r * h * 0.16;
}

void fragment() {
	vec2 p = at.xz;
	vec2 slope = (texture(ripples, p * 0.55 + vec2(0.013, 0.009) * TIME).xy - 0.5) * 0.10;
	slope += (texture(ripples, p.yx * 1.25 - vec2(0.021, -0.014) * TIME).xy - 0.5) * 0.07;
	slope += drip(p, 5.3, 0.13) + drip(p, 7.9, 0.57);
	vec3 n = normalize(vec3(slope.x, 1.0, slope.y));

	// Down through it to the bottom, or to the basin's side.
	vec3 look = normalize(world_at - CAMERA_POSITION_WORLD);
	vec3 bent = refract(look, normalize(vec3(slope.x * 2.0, 1.0, slope.y * 2.0)), 0.75);
	float steep = max(-bent.y, 0.25);
	float far = deep / steep;
	vec2 hit = p + bent.xz * far;
	float past = length(hit) - wide;
	vec2 on = past > 0.0 ? normalize(hit) * wide : hit;
	vec3 stone = texture(surface_color, vec3(on / 1.6, 3.0)).rgb * 0.62;
	float silt = texture(grime_noise, on * 0.8).r;
	stone *= mix(1.0, 0.6, smoothstep(0.25, 0.85, silt));
	stone *= past > 0.0 ? 0.55 : mix(1.0, 0.6, smoothstep(wide * 0.75, wide, length(hit)));
	if (past < 0.0 && coins > 0.0) {
		vec2 cell = floor(hit / 0.075);
		vec2 luck = hash2(cell);
		vec2 d = hit - (cell + 0.3 + 0.4 * hash2(cell + 7.0)) * 0.075;
		float coin = step(luck.x, coins) * (1.0 - smoothstep(0.0115, 0.0135, length(d)));
		stone = mix(stone, mix(vec3(0.42, 0.24, 0.07), vec3(0.20, 0.11, 0.05), luck.y), coin);
	}
	vec3 through = exp(-far * vec3(3.4, 2.3, 2.9));
	vec3 col = mix(murk, stone * 0.55, through);

	// Scum: a ragged band round the rim, and islands of dust adrift.
	float rag = texture(grime_noise, p * 0.9 + vec2(0.004, 0.002) * TIME).r;
	float bits = texture(grime_noise, p * 3.7 + vec2(0.006, 0.003) * TIME).r;
	float rim = smoothstep(0.16, 0.0, wide - length(p) + (rag - 0.5) * 0.22);
	float scum = clamp(rim * smoothstep(0.30, 0.62, bits + rim * 0.2) + smoothstep(0.74, 0.95, rag * 0.6 + bits * 0.4) * 0.6, 0.0, 1.0);
	col = mix(col, vec3(0.060, 0.056, 0.036) * (0.6 + 0.8 * bits), scum * 0.8 * scummy);

	ALBEDO = col;
	ROUGHNESS = mix(0.045, 0.6, scum * scummy);
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(n, vec3(0.0, 1.0, 0.0), scum * 0.7 * scummy), 0.0)).xyz);
}
