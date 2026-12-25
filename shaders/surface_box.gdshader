shader_type spatial;
// The same surfaces on the plain solid boxes (walls, counters, table tops), laid on by where
// they stand in the world: all CSG shapes, whose own coordinates stretch.
#include "res://shaders/surface.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform int kind = 0;
uniform vec2 tile = vec2(1.0);       // metres per repeat, along the grain and across it
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform float dirt : hint_range(0.0, 1.0) = 1.0;
uniform float peel : hint_range(0.0, 1.0) = 0.0;   // how much of the paint has come off
uniform vec3 bare : source_color = vec3(0.44, 0.41, 0.36);

varying vec3 world_at;
varying vec3 world_n;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void side(vec2 at, vec2 gx, vec2 gy, float w, vec3 u, vec3 v, inout vec4 c, inout vec3 bump, inout float ao) {
	c += textureGrad(surface_color, vec3(at / tile, float(kind)), gx / tile, gy / tile) * w;
	vec3 s = textureGrad(surface_shape, vec3(at / tile, float(kind)), gx / tile, gy / tile).rgb;
	bump += (u * (s.x * 2.0 - 1.0) - v * (s.y * 2.0 - 1.0)) * w;
	ao += s.b * w;
}

void fragment() {
	vec3 w = pow(abs(world_n), vec3(8.0));
	w /= w.x + w.y + w.z;
	vec3 dx = dFdx(world_at);
	vec3 dy = dFdy(world_at);
	vec4 c = vec4(0.0);
	vec3 bump = vec3(0.0);
	float ao = 0.0;
	if (w.x > 0.01) side(world_at.zy * vec2(1, -1), dx.zy * vec2(1, -1), dy.zy * vec2(1, -1), w.x, vec3(0, 0, 1), vec3(0, -1, 0), c, bump, ao);
	if (w.y > 0.01) side(world_at.xz, dx.xz, dy.xz, w.y, vec3(1, 0, 0), vec3(0, 0, 1), c, bump, ao);
	if (w.z > 0.01) side(world_at.xy * vec2(1, -1), dx.xy * vec2(1, -1), dy.xy * vec2(1, -1), w.z, vec3(1, 0, 0), vec3(0, -1, 0), c, bump, ao);

	vec3 col = tint * c.rgb * 2.0;
	float rough = roughness + (c.a - 0.5) * 0.9;
	if (peel > 0.0) {
		// Bare plaster where the paint flaked off: big areas, ragged at the edge.
		vec3 side_on = abs(world_n);
		vec2 q = side_on.x > 0.6 ? world_at.zy + 17.0 : side_on.z > 0.6 ? world_at.xy : world_at.xz + 31.0;
		float big = texture(grime_noise, q * 0.047 + 0.4).r;
		float mid = texture(grime_noise, q * 0.21).r;
		float small = texture(grime_noise, q * 1.3).r;
		float m = big * 0.45 + mid * 0.35 + small * 0.2 + (c.g - 0.45) * 0.25;
		float line = 0.80 - 0.25 * peel;
		float off = smoothstep(line, line + 0.012, m);
		float lip = smoothstep(line - 0.03, line, m) * (1.0 - off);
		col = mix(col * (1.0 + 0.25 * lip), bare * c.rgb * (1.6 + 0.8 * small), off);
		rough = mix(rough, 0.95, off);
		ao *= 1.0 - 0.35 * off * (1.0 - smoothstep(line + 0.012, line + 0.05, m));
	}
	float g = dirt_at(world_at, world_n) * dirt * mix(1.0, 0.15, metal);
	col = mix(col, col * vec3(0.52, 0.47, 0.40) + vec3(0.004, 0.0035, 0.0025), g * 0.75);
	ALBEDO = col;
	ROUGHNESS = clamp(rough + g * 0.16, 0.06, 1.0);
	METALLIC = metal * smoothstep(0.1, 0.35, c.g) * (1.0 - g * 0.35);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n + bump, 0.0)).xyz);
}
