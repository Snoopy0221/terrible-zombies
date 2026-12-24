shader_type spatial;
render_mode cull_disabled;
// A zombie's hair: strands stuck together with grease, dirt and blood, a broken hairline, patches
// torn out down to the scalp, loose locks. The meshes are made for it (assets/models/zombies/
// bodies/make_bodies.gd): UV2 runs across the strands (once round the head = 1) and along them
// from the crown (m); COLOR r: how far in from the hairline, g: 1 on a loose lock, b: how far along it.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D strands : filter_linear_mipmap_anisotropic, repeat_enable;   // zombie_hair.png
uniform vec3 tint : source_color = vec3(1.0);

instance uniform vec4 vary = vec4(0.3, 0.6, 0.4, 0.5);        // as in zombie_skin.gdshader

void fragment() {
	vec4 base = texture(albedo_tex, UV);
	vec2 at = vec2(UV2.x * 8.0, UV2.y * 7.0);
	vec4 s = texture(strands, at);
	float beside = texture(strands, at + vec2(0.006, 0.0)).r;
	float clump = texture(strands, vec2(UV2.x * 2.0 + vary.x, UV2.y * 4.0)).g;
	float patch_ = texture(strands, vec2(UV2.x + vary.y, UV2.y * 3.0 + vary.x)).b;
	float lock = step(0.5, COLOR.g);

	// Torn out in places, thin between the clumps, and no two strands end together.
	float bald = mix(0.92, 0.77, vary.w) - patch_ + (s.a - 0.5) * 0.18;
	float edge = COLOR.r * 2.2 + 0.62 - s.a * 1.5;
	float thin = s.r + clump * 0.6 - 0.36;
	float cap = min(base.a, 0.5 + min(min(bald * 6.0, edge * 2.5), thin * 3.0));
	float loose = 0.5 + (s.r - mix(0.30, 0.70, COLOR.b)) * 3.0;
	ALPHA = clamp(mix(cap, loose, lock), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;

	vec3 c = base.rgb * tint * (0.30 + 1.25 * s.r) * mix(0.55, 1.25, clump);
	// Dust and ground-in dirt; blood dried into it.
	float dirt = smoothstep(0.60, 0.38, patch_) * 0.65 + 0.2;
	c = mix(c, vec3(0.040, 0.032, 0.023) * (0.25 + 1.4 * s.r), dirt * 0.75);
	float blood = smoothstep(0.0, 0.07, texture(strands, vec2(UV2.x + vary.z, UV2.y * 2.0 + vary.w)).b - mix(0.84, 0.66, vary.w));
	c = mix(c, vec3(0.026, 0.0030, 0.0022) * (0.15 + 1.4 * s.r), blood * 0.85);
	ALBEDO = c;

	// Each strand is round.
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 across = px * dFdy(UV2.y) - py * dFdx(UV2.y);
	across *= sign(dot(vec2(dFdx(UV2.x), dFdy(UV2.x)), vec2(dFdy(UV2.y), -dFdx(UV2.y))));
	float len = length(across);
	if (len > 1e-9) {
		NORMAL = normalize(NORMAL - across / len * clamp((beside - s.r) * 3.5, -0.9, 0.9) - across / len * (clump - 0.5) * 0.5);
	}
	ROUGHNESS = mix(mix(0.78, 0.52, clump), 0.42, blood);
	SPECULAR = 0.05 + 0.35 * s.r * s.r;
	AO = 0.45 + 0.55 * s.r;
	AO_LIGHT_AFFECT = 0.5;
}
