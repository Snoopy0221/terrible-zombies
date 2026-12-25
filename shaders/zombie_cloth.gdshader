shader_type spatial;
render_mode cull_disabled;
// What the dead wear (scripts/zombies/zombie_skin.gd): creased, threadbare, filthy, torn, and
// soaked with blood that has dried brown at the edges.

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D folds : filter_linear_mipmap_anisotropic, repeat_enable;   // zombie_folds.png
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;   // zombie_weave.png
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float cloth : hint_range(0.0, 1.0) = 1.0;     // 0 for hats, shoes, belts: no threads, no tears
uniform float rot : hint_range(0.0, 1.0) = 1.0;

instance uniform vec4 vary = vec4(0.3, 0.6, 0.4, 0.5);        // as in zombie_skin.gdshader
instance uniform vec3 dye : source_color = vec3(1.0);         // so no two wear quite the same

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	vec4 f = texture(folds, UV * 1.7 + vary.yx);
	vec3 w = texture(weave, UV * 7.0).rgb;
	float stain = f.a;
	float old_blood = smoothstep(0.45, 0.75, (col.r - col.g) / max(col.r, 0.02)) * smoothstep(0.012, 0.03, col.r) * rot;

	vec3 c = col * tint * dye;
	c = mix(c, c * (0.66 + 0.55 * w.b), cloth);
	// Sun-bleached, sweated through, ground-in dirt; the lower down the more it's been dragged through.
	c *= mix(1.0, 0.72, rot);
	float dirt = smoothstep(0.40, 0.72, stain * 0.7 + f.b * 0.3) * rot;
	c = mix(c, c * 0.42 + vec3(0.016, 0.011, 0.007), dirt * 0.85);

	// Scuffed down where it is hard.
	float scuff = smoothstep(0.60, 0.72, f.b * 0.6 + f.a * 0.4) * (1.0 - cloth) * rot;
	c = mix(c, c * 0.5 + 0.03, scuff * 0.6);

	// Torn: threads round the edge, dark raw skin behind.
	float t = f.b + (w.b - 0.5) * 0.07;
	float hole = smoothstep(0.80, 0.815, t) * cloth * rot;
	float fray = smoothstep(0.745, 0.80, t) * cloth * rot * (1.0 - hole);
	c = mix(c, c * 1.5 + 0.018, fray * (0.3 + 0.7 * w.b));

	// Blood: what's in the texture, and more soaked in, how much depends on who it is.
	float soaked = smoothstep(0.0, 0.05, stain - mix(0.86, 0.66, vary.w)) * rot;
	float blood = max(old_blood, soaked);
	float wet = smoothstep(0.52, 0.66, stain + 0.25 * (f.b - 0.5) + 0.08 * old_blood) * blood;
	vec3 gore = mix(vec3(0.028, 0.008, 0.005), vec3(0.046, 0.002, 0.0025), wet) * mix(1.0, 0.7 + 0.5 * w.b, cloth);
	c = mix(c, gore, blood * 0.94);
	c = mix(c, vec3(0.055, 0.014, 0.012) * (0.4 + stain), hole);
	ALBEDO = c;

	vec2 n = texture(normal_tex, UV).xy * 2.0 - 1.0;
	n += (f.xy * 2.0 - 1.0) * mix(0.25, 0.75, cloth) + (w.xy * 2.0 - 1.0) * 0.55 * cloth;
	NORMAL_MAP = vec3(clamp(n, -0.95, 0.95) * 0.5 + 0.5, 1.0);
	float rough = clamp(max(roughness, 0.45 * rot) + scuff * 0.3 + dirt * 0.25 + (stain - 0.5) * 0.3, 0.12, 1.0);
	ROUGHNESS = mix(mix(rough, 0.45, hole), mix(0.88, 0.34, wet), blood);
	SPECULAR = mix(mix(0.5, 0.25, cloth), 0.45, max(wet, hole * 0.6));
}
