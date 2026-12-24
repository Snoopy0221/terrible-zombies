shader_type spatial;
// A zombie's eyes: yellowed, bloodshot, the irises clouded over. Both eyes are in one texture;
// the two discs below are where.

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;   // zombie_skin.png

instance uniform vec4 vary = vec4(0.3, 0.6, 0.4, 0.5);

const vec2 A = vec2(0.703, 0.293);
const vec2 B = vec2(0.289, 0.707);

void fragment() {
	float d = min(length(UV - A), length(UV - B)) / 0.12;   // 1 at the iris's edge
	vec4 s = texture(detail, UV * 1.4 + vary.xy);
	vec3 white = mix(vec3(0.36, 0.33, 0.23), vec3(0.30, 0.17, 0.12), smoothstep(1.2, 2.2, d));
	white = mix(white, vec3(0.26, 0.02, 0.018), s.b * smoothstep(0.95, 1.7, d) * 0.9);
	vec3 iris = mix(vec3(0.33, 0.37, 0.37), vec3(0.20, 0.235, 0.24), smoothstep(0.3, 0.95, d)) * (0.75 + 0.5 * s.a);
	iris = mix(iris, vec3(0.10, 0.11, 0.115), smoothstep(0.42, 0.30, d) * mix(0.35, 0.95, vary.z));
	vec3 c = mix(iris, white, smoothstep(0.96, 1.08, d));
	c *= mix(1.0, 0.45, smoothstep(0.18, 0.0, abs(d - 1.0)));   // the ring round it
	ALBEDO = c * 0.5;
	ROUGHNESS = 0.10 + 0.25 * smoothstep(0.55, 0.7, s.a);
	SPECULAR = 0.6;
}
