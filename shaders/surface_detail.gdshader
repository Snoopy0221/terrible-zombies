shader_type spatial;
// Room dressing (casino_details.gd's Kit): one material for everything plain in a room's
// mesh. The vertices say what each part is:
//   COLOR    its colour (sRGB), and in alpha how much it's metal
//   UV       where on the surface sheet, along the grain
//   UV2      x: the kind, plus 16 if it gets dirty; y: roughness
//   CUSTOM0  xy: where on the face from its middle, zw: half the face's size (m), for the
//            worn, rounded edges
#include "res://shaders/surface.gdshaderinc"

varying vec3 world_at;
varying vec3 world_n;
varying vec4 face;
varying flat vec3 base;
varying flat float metal;
varying flat vec2 what;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	face = CUSTOM0;
	base = to_linear(COLOR.rgb);
	metal = COLOR.a;
	what = UV2;
}

void fragment() {
	bool dirty = what.x > 15.5;
	float kind = round(dirty ? what.x - 16.0 : what.x);
	vec4 c = texture(surface_color, vec3(UV, kind));
	vec3 s = texture(surface_shape, vec3(UV, kind)).rgb;
	vec3 n = vec3(s.xy * 2.0 - 1.0, 0.0);
	n.z = sqrt(max(1.0 - dot(n.xy, n.xy), 0.05));

	// Edges: a few millimetres rounded off, catching the light, with the finish rubbed thin.
	vec2 d = face.zw - abs(face.xy);
	float r = min(0.007, 0.35 * min(face.z, face.w));
	float px = max(fwidth(face.x), fwidth(face.y));
	float near_enough = clamp(r / max(px, 1e-5), 0.0, 1.0);
	vec2 bend = clamp(1.0 - d / r, 0.0, 1.0) * near_enough;
	n.xy += sign(face.xy) * bend * 0.75;
	float rub = smoothstep(0.012, 0.0, min(d.x, d.y) + (c.a - 0.45) * 0.05) * near_enough;

	vec3 col = base * c.rgb * 2.0;
	col = mix(col, col * 1.45 + 0.012, rub * 0.55);
	float rough = what.y + (c.a - 0.5) * 0.9 + rub * 0.08;
	float m = metal * smoothstep(0.1, 0.35, c.g);
	if (dirty) {
		float g = dirt_at(world_at, world_n) * mix(1.0, 0.15, metal);   // metal gets wiped
		col = mix(col, col * vec3(0.52, 0.47, 0.40) + vec3(0.004, 0.0035, 0.0025), g * 0.75);
		rough += g * 0.16;
		m *= 1.0 - g * 0.35;
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.06, 1.0);
	METALLIC = m;
	AO = s.b;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z);
}
