shader_type spatial;
render_mode cull_disabled;
// Dead skin, for the zombies and the corpses (scripts/zombies/zombie_skin.gd gives each one its
// own `vary`): grey and mottled, with veins, pores, bruises and open sores, sunken eyes, filthy
// fingers, and blood that is wet here and dried there. The places on the face and hands go by the
// texture layout all the bodies share.
// The bodies the zombies wear (assets/models/zombies/bodies) have more to them, marked by a whole
// number added to UV.x: 2 teeth, 3 gums, 4 torn flesh, 5 bone.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;   // zombie_skin.png
uniform vec3 tint : source_color = vec3(1.0);
uniform float rot : hint_range(0.0, 1.0) = 1.0;      // how long dead: a fresh corpse 0.35, a zombie 1

// xy: where its blotches are, z: which way its skin has gone (blue, green, yellow), w: how bloody
instance uniform vec4 vary = vec4(0.3, 0.6, 0.4, 0.5);

const vec2 EYE_A = vec2(0.840, 0.482);
const vec2 EYE_B = vec2(0.840, 0.549);
const vec2 MOUTH = vec2(0.912, 0.5155);

// Teeth, gums, torn flesh and bone.
void inside(vec2 uv, vec4 who, sampler2D noise, out vec3 c, out vec3 n, out float rough) {
	vec4 fine = texture(noise, uv * vec2(3.0, 1.0));
	vec4 fibre = texture(noise, vec2(uv.x * 4.0, uv.y * 0.6) + who.xy);
	n = vec3(fibre.xy, 1.0);
	if (uv.x < 3.0) {
		// Brown at the gum, yellow, chipped and stained; blood between them.
		vec3 tooth = mix(vec3(0.105, 0.055, 0.020), vec3(0.27, 0.215, 0.105), smoothstep(0.15, 0.75, uv.y + (fine.a - 0.5) * 0.7));
		float which = (uv.x - 2.0) * 7.0;
		tooth *= mix(0.45, 1.0, fract(floor(which) * 0.37 + who.x)) * (0.45 + 0.9 * fine.a);
		tooth *= mix(0.25, 1.0, smoothstep(0.5, 0.30, abs(fract(which) - 0.5)));   // dark between them
		float bloody = smoothstep(0.55, 0.15, uv.y + (fine.a - 0.5) * 1.2 - who.w * 0.35);
		c = mix(tooth, vec3(0.050, 0.004, 0.003), bloody * 0.85);
		n = vec3(fine.xy * 0.5 + 0.25, 1.0);
		rough = 0.26 + 0.2 * fine.a;
	} else if (uv.x < 4.0) {
		c = mix(vec3(0.085, 0.022, 0.020), vec3(0.030, 0.004, 0.005), smoothstep(0.4, 0.62, fine.a));
		rough = 0.24;
	} else if (uv.x < 5.0) {
		// Meat in strings, yellow fat and skin at the rim, dark and wet in the middle.
		c = vec3(0.070, 0.0040, 0.0040) * (0.35 + 1.3 * fibre.a) * mix(0.30, 1.0, smoothstep(0.0, 0.7, uv.y));
		c = mix(c, vec3(0.105, 0.042, 0.022), smoothstep(0.78, 0.92, uv.y) * smoothstep(0.46, 0.62, fine.a) * 0.7);
		c = mix(c, vec3(0.018, 0.0012, 0.0015), smoothstep(0.52, 0.72, fine.b + fibre.b * 0.5));
		rough = mix(0.20, 0.45, fibre.a);
	} else {
		c = mix(vec3(0.27, 0.205, 0.13), vec3(0.070, 0.006, 0.0045), smoothstep(0.75, 0.10, uv.y + (fine.a - 0.5) * 0.9));
		c *= 0.6 + 0.6 * fine.a;
		rough = 0.38;
	}
}

void fragment() {
	if (UV.x > 1.5) {
		vec3 c;
		vec3 n;
		float rough;
		inside(UV, vary, detail, c, n, rough);
		ALBEDO = c;
		NORMAL_MAP = n;
		ROUGHNESS = rough;
		SPECULAR = 0.55;
	} else {
		vec3 col = texture(albedo_tex, UV).rgb;
		vec4 fine = texture(detail, UV * 9.0);
		vec4 wide = texture(detail, UV * 2.1 + vary.xy);
		float old_blood = smoothstep(0.45, 0.75, (col.r - col.g) / max(col.r, 0.02));
		float blotch = wide.a;
		// Smeared round the mouth, not painted on.
		old_blood *= mix(1.0, smoothstep(0.42, 0.62, fine.a * 0.75 + blotch * 0.25 + 0.12 * smoothstep(0.0, 0.01, UV.x - MOUTH.x)
				- 0.35 * smoothstep(0.0, 0.012, MOUTH.x - 0.006 - UV.x)), smoothstep(0.07, 0.05, length(UV - MOUTH)) * rot);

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

		// The scalp: stubble, scabs and dirt, up to a ragged hairline.
		float scalp = smoothstep(0.80, 0.755, UV.x - 0.07 * smoothstep(0.07, 0.14, abs(UV.y - 0.5155)) + (fine.a - 0.5) * 0.05)
				* step(0.635, UV.x) * step(0.18, UV.y) * step(UV.y, 0.86) * rot;
		skin *= mix(vec3(1.0), vec3(0.42, 0.37, 0.33) * (0.45 + 1.1 * fine.a), scalp);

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
		float lips = smoothstep(0.07, 0.04, length(m)) * rot;   // dried on, mostly: it isn't lipstick
		float wet = smoothstep(0.40, 0.60, fine.a * 0.5 + blotch * 0.5 + 0.06 * chin);
		wet *= 1.0 - 0.65 * lips;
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
		// The inside of the mouth: dark, wet, darker the further back.
		float mouth = step(0.7635, UV.x) * step(0.862, UV.y) * step(UV.x, 0.926) * rot;
		vec3 throat = mix(vec3(0.0015, 0.0003, 0.0003), vec3(0.045, 0.0060, 0.0050) * (0.4 + fine.a), smoothstep(0.90, 0.985, UV.y));
		ALBEDO = mix(ALBEDO, throat, mouth);
		ROUGHNESS = mix(ROUGHNESS, 0.42, mouth);
		SPECULAR = mix(SPECULAR, 0.25, mouth);
		SSS_STRENGTH = 0.22 * (1.0 - blood) * (1.0 - filth);
	}
}
