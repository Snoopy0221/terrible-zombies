shader_type spatial;
// PBR surface for level geometry: albedo, OpenGL normal and ORM (AO, roughness,
// metal) maps projected by world position on all three axes (triplanar), so
// CSG boxes of any size get the texture at its real scale with no stretching.
// On top: grime from world-space noise (never repeats), heavier near the
// floor, and optional wet puddles on upward faces.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tile_size = 2.0;            // metres per texture repeat
uniform float normal_strength = 1.0;
uniform float roughness_scale = 1.0;

uniform sampler2D grime_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 grime_color : source_color = vec3(0.16, 0.14, 0.11);
uniform float grime_scale = 9.0;          // metres per noise repeat
uniform float grime_amount : hint_range(0.0, 1.0) = 0.45;
uniform float floor_grime : hint_range(0.0, 1.0) = 0.35;  // extra grime low on walls

uniform float wetness : hint_range(0.0, 1.0) = 0.0;       // puddles on upward faces
uniform float wet_coverage : hint_range(0.0, 1.0) = 0.4;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 unpack_n(vec4 t) {
	vec3 n = t.xyz * 2.0 - 1.0;
	n.xy *= normal_strength;
	return n;
}

void fragment() {
	vec3 bw = pow(abs(wnrm), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec2 uv_x = vec2(wpos.z, -wpos.y) / tile_size;
	vec2 uv_y = wpos.xz / tile_size;
	vec2 uv_z = vec2(wpos.x, -wpos.y) / tile_size;

	vec3 alb = texture(albedo_tex, uv_x).rgb * bw.x + texture(albedo_tex, uv_y).rgb * bw.y + texture(albedo_tex, uv_z).rgb * bw.z;
	vec3 orm = texture(orm_tex, uv_x).rgb * bw.x + texture(orm_tex, uv_y).rgb * bw.y + texture(orm_tex, uv_z).rgb * bw.z;

	// Whiteout-blended triplanar normals (world space).
	vec3 tx = unpack_n(texture(normal_tex, uv_x));
	vec3 ty = unpack_n(texture(normal_tex, uv_y));
	vec3 tz = unpack_n(texture(normal_tex, uv_z));
	tx = vec3(tx.xy + wnrm.zy, abs(tx.z) * wnrm.x);
	ty = vec3(ty.xy + wnrm.xz, abs(ty.z) * wnrm.y);
	tz = vec3(tz.xy + wnrm.xy, abs(tz.z) * wnrm.z);
	vec3 n = normalize(tx.zyx * bw.x + ty.xzy * bw.y + tz.xyz * bw.z);

	// Grime: big soft blotches, more of it near the floor on walls.
	float g = texture(grime_noise, wpos.xz / grime_scale + wpos.y * 0.03).r;
	float low = (1.0 - smoothstep(0.0, 1.4, wpos.y)) * (1.0 - bw.y) * floor_grime;
	float grime = clamp(smoothstep(0.35, 0.85, g) * grime_amount + low, 0.0, 1.0);
	alb = mix(alb * tint, grime_color, grime * 0.75);
	float rough = clamp(orm.g * roughness_scale + grime * 0.1, 0.0, 1.0);

	// Puddles: smooth, dark, flat where the noise dips, only on the floor.
	float pn = texture(grime_noise, wpos.xz / (grime_scale * 0.6) + vec2(0.37, 0.71)).r;
	float puddle = smoothstep(1.0 - wet_coverage, 1.0 - wet_coverage + 0.06, 1.0 - pn) * wetness * smoothstep(0.7, 0.95, wnrm.y);
	alb *= mix(1.0, 0.55, puddle);
	rough = mix(rough, 0.04, puddle);
	n = normalize(mix(n, wnrm, puddle));

	ALBEDO = alb;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = rough;
	METALLIC = orm.b;
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
