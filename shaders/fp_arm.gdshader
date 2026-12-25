shader_type spatial;
// The first-person hands and forearms (scripts/weapons/fp_hands.gd): skin with pores, uneven
// colour and light coming through it, or a cloth sleeve with folds. The wrist bends, so the
// forearm runs back to the player's elbow wherever the gun goes.

uniform vec3 tint : source_color = vec3(0.8, 0.62, 0.52);
uniform bool cloth = false;
uniform float over = 0.0;             // m this lies above the skin (the sleeve)
uniform bool bare = false;             // no sleeve on: the arm runs smoothly on from the wrist
uniform float roughness : hint_range(0.0, 1.0) = 0.52;
uniform float scatter : hint_range(0.0, 1.0) = 0.35;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D patches : hint_default_white, filter_linear_mipmap, repeat_enable;

instance uniform vec3 wrist = vec3(0.0);
instance uniform vec3 arm = vec3(0.0, 0.0, 1.0);      // the way the modelled forearm runs from it
instance uniform vec3 toward = vec3(0.0, 0.0, 1.0);   // the way it should run
// Past this far along it (m; 0: never) the arm was modelled going another way, `upper`: straightened.
instance uniform float elbow = 0.0;
instance uniform vec3 upper = vec3(0.0, 0.0, 1.0);

varying vec3 at;
varying vec3 at_n;
varying vec2 baked;   // vertex colour, if the hand has one: x how open to the light, y 1 less where blood shows

vec3 turn(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	if (elbow > 0.0) {
		float past = dot(VERTEX - wrist, arm);
		vec3 hinge = cross(upper, arm);
		float bent = length(hinge);
		if (past > elbow - 0.09 && bent > 0.001) {
			float a = asin(clamp(bent, 0.0, 1.0)) * smoothstep(-0.05, 0.05, past - elbow);
			vec3 pivot = wrist + arm * elbow;
			VERTEX = pivot + turn(VERTEX - pivot, hinge / bent, a);
			NORMAL = turn(NORMAL, hinge / bent, a);
		}
	}
	at = VERTEX;
	at_n = NORMAL;
	baked = COLOR.rg;
	float past = dot(VERTEX - wrist, arm);
	vec3 out_from = VERTEX - wrist - arm * past;
	float r = max(length(out_from), 1e-4);
	// The model's wrist is stitched on with square corners: rounded off.
	float wide = min(r, 0.0165);
	float seam = smoothstep(-0.012, -0.002, past) * smoothstep(0.045, 0.03, past);
	vec3 trim = out_from * (mix(r, wide, seam) / r - 1.0);
	VERTEX += trim;
	out_from += trim;
	r = max(length(out_from), 1e-4);
	// Up the forearm an even taper: the model has knobs where its joints are.
	float even = bare ? smoothstep(0.015, 0.05, past) : smoothstep(0.055, 0.12, past);
	float to = 0.0225 + 0.024 * past + over;
	NORMAL = normalize(mix(NORMAL, out_from / r, even));
	if (cloth) {
		// The cuff stands out from the wrist a little; the sleeve hangs looser towards the elbow.
		to += 0.0011 * sin(past * 71.0 + 2.0 * sin(past * 23.0));
		r -= 0.0022 * smoothstep(0.062, 0.05, past);
	} else if (!bare) {
		to = mix(to, 0.005, smoothstep(0.058, 0.075, past));   // the arm in the sleeve never pokes out of it
		even = smoothstep(0.052, 0.07, past);
	}
	VERTEX += out_from / max(length(out_from), 1e-4) * mix(length(out_from) - r, to - length(out_from), even);
	vec3 axis = cross(arm, toward);
	float s = length(axis);
	if (s > 0.001) {
		float a = min(atan(s, dot(arm, toward)), 1.1);
		a *= smoothstep(-0.008, 0.075, dot(VERTEX - wrist, arm));
		VERTEX = wrist + turn(VERTEX - wrist, axis / s, a);
		NORMAL = turn(NORMAL, axis / s, a);
	}
}

vec3 bump_at(vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec2 x = texture(pores, p.zy * scale).xy * 2.0 - 1.0;
	vec2 y = texture(pores, p.xz * scale).xy * 2.0 - 1.0;
	vec2 z = texture(pores, p.xy * scale).xy * 2.0 - 1.0;
	return vec3(0.0, x.y, x.x) * w.x + vec3(y.x, 0.0, y.y) * w.y + vec3(z.x, z.y, 0.0) * w.z;
}

void fragment() {
	vec3 n = normalize(at_n);
	float along = dot(at - wrist, arm);
	float blotch = texture(patches, at.xz * 7.0 + at.y * vec2(3.1, 5.3)).r;
	vec3 bump;
	vec3 col = tint;
	if (cloth) {
		// Folds: soft rolls round the arm, slanting and breaking up, over the weave.
		vec3 off = at - wrist - arm * along;
		vec3 side = normalize(cross(arm, vec3(0.0, 1.0, 0.0)));
		float cx = dot(off, side) * 30.0;
		float cy = dot(off, cross(side, arm)) * 30.0;
		float waver = texture(patches, vec2(along * 1.1, cx * 0.05 + cy * 0.03)).r * 9.0;
		float a = along * 88.0 + cx * 0.9 + waver * 2.2;
		float b = along * 53.0 - cy * 1.1 + waver * 3.1;
		float deep = (0.35 + 0.5 * smoothstep(0.13, 0.07, along) + 0.5 * smoothstep(0.15, 0.22, along)) * smoothstep(0.052, 0.07, along);
		bump = arm * -(cos(a) * 0.22 + cos(b) * 0.18) * deep + bump_at(at, n, 34.0) * 0.35;
		float h = sin(a) * 0.5 + sin(b) * 0.5;
		col *= 0.86 * (1.0 + 0.04 * h * deep);
		col *= mix(0.93, 1.03, blotch);
		// The cuff: a turned hem and its line of stitching.
		float hem = abs(along - 0.056);
		col *= mix(0.72, 1.0, smoothstep(0.0, 0.0012, hem));
		bump += arm * (along - 0.056) / 0.0022 * exp(-pow(hem / 0.0022, 2.0)) * 0.6;
		float stitch = smoothstep(0.0007, 0.0003, abs(along - 0.0525)) * step(0.35, fract(atan(cy, cx) * 26.0 / TAU * 3.0));
		col *= 1.0 - 0.3 * stitch;
	} else {
		bump = bump_at(at, n, 24.0) * 0.45 + bump_at(at, n, 7.0) * 0.18;
		// Blood under the skin: redder and paler patches.
		col *= mix(vec3(0.95, 0.86, 0.83), vec3(1.02, 1.01, 1.0), smoothstep(0.3, 0.7, blotch));
		col *= vec3(0.80, 0.755, 0.72);   // (this close to the eye and the lamps, a skin photo's average looks bleached)
		col *= mix(vec3(1.0, 0.76, 0.72), vec3(1.0), baked.y);
		// Where fingers meet each other or the gun the light comes through flesh: dark, and red.
		float open = smoothstep(0.05, 0.85, baked.x);
		col *= mix(vec3(0.42, 0.25, 0.21), vec3(1.0), open);
		AO = mix(0.35, 1.0, open);
		AO_LIGHT_AFFECT = 0.35;
		SSS_STRENGTH = scatter;
		RIM = 0.15;
		RIM_TINT = 0.6;
	}
	ALBEDO = col;
	ROUGHNESS = clamp(roughness + (blotch - 0.5) * 0.3, 0.2, 1.0);
	SPECULAR = cloth ? 0.25 : 0.45;
	// The bump is in the model's space; near enough, as only its tilt matters.
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * bump));
}
