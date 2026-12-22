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

	// Only the sides that show are looked up: walls and floors face one axis, so
	// two lookups in three counted for nothing. (The slopes are worked out before
	// the ifs, where they'd be undefined.)
	vec3 dx = dFdx(wpos) / tile_size;
	vec3 dy = dFdy(wpos) / tile_size;
	vec3 alb = vec3(0.0);
	vec3 orm = vec3(0.0);
	vec3 n = vec3(0.0);   // whiteout-blended triplanar normals (world space)
	if (bw.x > 0.0001) {
		vec2 uv = vec2(wpos.z, -wpos.y) / tile_size;
		vec2 gx = vec2(dx.z, -dx.y);
		vec2 gy = vec2(dy.z, -dy.y);
		alb += textureGrad(albedo_tex, uv, gx, gy).rgb * bw.x;
		orm += textureGrad(orm_tex, uv, gx, gy).rgb * bw.x;
		vec3 t = unpack_n(textureGrad(normal_tex, uv, gx, gy));
		n += vec3(t.xy + wnrm.zy, abs(t.z) * wnrm.x).zyx * bw.x;
	}
	if (bw.y > 0.0001) {
		vec2 uv = wpos.xz / tile_size;
		alb += textureGrad(albedo_tex, uv, dx.xz, dy.xz).rgb * bw.y;
		orm += textureGrad(orm_tex, uv, dx.xz, dy.xz).rgb * bw.y;
		vec3 t = unpack_n(textureGrad(normal_tex, uv, dx.xz, dy.xz));
		n += vec3(t.xy + wnrm.xz, abs(t.z) * wnrm.y).xzy * bw.y;
	}
	if (bw.z > 0.0001) {
		vec2 uv = vec2(wpos.x, -wpos.y) / tile_size;
		vec2 gx = vec2(dx.x, -dx.y);
		vec2 gy = vec2(dy.x, -dy.y);
		alb += textureGrad(albedo_tex, uv, gx, gy).rgb * bw.z;
		orm += textureGrad(orm_tex, uv, gx, gy).rgb * bw.z;
		vec3 t = unpack_n(textureGrad(normal_tex, uv, gx, gy));
		n += vec3(t.xy + wnrm.xy, abs(t.z) * wnrm.z) * bw.z;
	}
	n = normalize(n);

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
