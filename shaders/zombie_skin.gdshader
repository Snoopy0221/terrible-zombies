shader_type spatial;
render_mode cull_disabled;
// Dead skin, for the zombies and the corpses (scripts/zombies/zombie_skin.gd gives each one its
// own `vary`): grey and mottled, with veins, pores, bruises and open sores, sunken eyes, filthy
// fingers, and blood that is wet here and dried there. The places on the face and hands go by the
// texture layout all the bodies share.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;   // zombie_skin.png
uniform vec3 tint : source_color = vec3(1.0);
uniform float rot : hint_range(0.0, 1.0) = 1.0;      // how long dead: a fresh corpse 0.35, a zombie 1

// xy: where its blotches are, z: which way its skin has gone (blue, green, yellow), w: how bloody
instance uniform vec4 vary = vec4(0.3, 0.6, 0.4, 0.5);

const vec2 EYE_A = vec2(0.840, 0.482);
const vec2 EYE_B = vec2(0.840, 0.549);
const vec2 MOUTH = vec2(0.912, 0.5155);

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	vec4 fine = texture(detail, UV * 9.0);
	vec4 wide = texture(detail, UV * 2.1 + vary.xy);
	float old_blood = smoothstep(0.45, 0.75, (col.r - col.g) / max(col.r, 0.02));
	float blotch = wide.a;

	// Drained of blood, then gone off.
	float luma = dot(col, vec3(0.3, 0.6, 0.1));
	vec3 gone = vary.z < 0.5 ? mix(vec3(0.74, 0.80, 0.86), vec3(0.76, 0.84, 0.66), vary.z * 2.0)
			: mix(vec3(0.76, 0.84, 0.66), vec3(0.93, 0.82, 0.60), vary.z * 2.0 - 1.0);
	vec3 skin = mix(col, luma * gone, 0.68 * rot) * mix(1.0, 0.50, rot);
	skin *= mix(1.0, 0.72 + 0.5 * fine.a, 0.6);
	// Blood settled under it in dark patches, veins showing through, more where it's blotchy.
	float bruise = smoothstep(0.53, 0.76, blotch) * rot;
	skin = mix(skin, skin * vec3(0.50, 0.36, 0.44), bruise * 0.85);
	skin = mix(skin, skin * vec3(0.44, 0.42, 0.55), wide.b * (0.35 + 0.5 * bruise) * rot);
	// Sunk eyes, dark lids.
	float socket = max(smoothstep(0.046, 0.008, length(UV - EYE_A)), smoothstep(0.046, 0.008, length(UV - EYE_B)));
	skin *= mix(vec3(1.0), vec3(0.34, 0.21, 0.20), socket * mix(0.4, 0.8, rot));

	// Fingers they dug themselves out with.
	float hand = step(0.79, UV.y) * step(0.35, UV.x) * step(UV.x, 0.772);
	float tips = hand * smoothstep(0.035, 0.105, min(length(UV - vec2(0.478, 0.905)), length(UV - vec2(0.642, 0.905))));
	float filth = clamp(tips * (0.55 + fine.a) + smoothstep(0.42, 0.30, blotch) * 0.45, 0.0, 1.0) * rot;
	skin = mix(skin, vec3(0.030, 0.022, 0.015), filth * 0.8);

	// Sores: skin gone, wet and raw, a pale rim round them.
	float open_at = blotch * 0.75 + fine.a * 0.25;
	float raw = smoothstep(0.715, 0.75, open_at) * rot;
	float rim = smoothstep(0.66, 0.71, open_at) * rot - raw;
	skin = mix(skin, skin * vec3(1.35, 1.12, 0.72), rim * 0.7);

	// Fresh blood down the chin, in runs.
	vec2 m = UV - MOUTH;
	float runs = smoothstep(0.011 + 0.03 * smoothstep(0.0, 0.03, m.x) * fine.a, 0.004, abs(m.y + (wide.a - 0.5) * 0.02) * mix(1.0, 0.55, smoothstep(0.0, 0.03, m.x)));
	float chin = runs * smoothstep(-0.018, -0.006, m.x) * smoothstep(0.03 + 0.09 * vary.w, 0.02, m.x) * step(0.25, vary.w) * rot;
	float blood = max(max(old_blood, chin), raw);
	float wet = smoothstep(0.40, 0.60, fine.a * 0.5 + blotch * 0.5 + 0.06 * chin);
	vec3 gore = mix(vec3(0.030, 0.0075, 0.005), vec3(0.070, 0.0025, 0.003), wet);
	gore = mix(gore, vec3(0.095, 0.013, 0.011) * (0.5 + fine.a), raw * (1.0 - old_blood) * 0.7);
	ALBEDO = mix(skin * tint, gore * mix(vec3(1.0), tint, 0.5), blood);

	vec2 n = (fine.xy * 2.0 - 1.0) * 0.55 + (wide.xy * 2.0 - 1.0) * 0.35;
	n *= mix(1.0, 0.5, blood * wet);
	NORMAL_MAP = vec3(n * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	// Clammy: greasy where it isn't dirty.
	float rough = mix(0.62, 0.42, smoothstep(0.35, 0.65, blotch)) + (fine.a - 0.5) * 0.4 + filth * 0.3;
	ROUGHNESS = clamp(mix(rough, mix(0.78, 0.24, wet), blood), 0.08, 1.0);
	SPECULAR = mix(0.42, 0.6, blood * wet);
	SSS_STRENGTH = 0.22 * (1.0 - blood) * (1.0 - filth);
}
