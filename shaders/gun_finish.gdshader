shader_type spatial;
// What guns are finished in (scripts/weapons/gun_finish.gd): blued or painted steel, polymer,
// wood. Laid on in the part's own space, so it stays put as the gun moves; rubbed down to
// the bare metal along the edges and handled smooth in patches.

#include "res://shaders/surface.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.3);
uniform float metal : hint_range(0.0, 1.0) = 0.8;
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform int kind = 2;                 // layer of the surface sheets
uniform vec2 tile = vec2(0.22);       // m per repeat: along the barrel, across it
uniform float relief = 0.5;
uniform float detail = 0.75;           // how much of the sheet's own colour shows
uniform float stipple = 0.0;          // moulded polymer's fine grain
uniform vec3 under : source_color = vec3(0.62, 0.62, 0.61);   // what shows where it's worn
uniform float under_metal : hint_range(0.0, 1.0) = 0.9;
uniform float wear : hint_range(0.0, 1.0) = 0.6;

instance uniform vec3 box_half = vec3(100.0);   // a plain box's half size (m): its edges get rounded

varying vec3 at;
varying vec3 at_n;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	at = VERTEX;
	at_n = NORMAL;
	at *= size / max(max(size.x, size.y), max(size.z, 1e-5));   // an unevenly scaled part, evened out
}

void lay(vec2 p, vec2 gx, vec2 gy, float w, vec3 u, vec3 v, inout vec4 c, inout vec3 bump, inout float ao) {
	c += textureGrad(surface_color, vec3(p / tile, float(kind)), gx / tile, gy / tile) * w;
	vec3 s = textureGrad(surface_shape, vec3(p / tile, float(kind)), gx / tile, gy / tile).rgb;
	bump += (u * (s.x * 2.0 - 1.0) - v * (s.y * 2.0 - 1.0)) * w;
	ao += s.b * w;
}

void fragment() {
	vec3 n = normalize(at_n);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	vec4 c = vec4(0.0);
	vec3 bump = vec3(0.0);
	float ao = 0.0;
	if (w.x > 0.02) lay(at.zy, dx.zy, dy.zy, w.x, vec3(0, 0, 1), vec3(0, 1, 0), c, bump, ao);
	if (w.y > 0.02) lay(at.zx, dx.zx, dy.zx, w.y, vec3(0, 0, 1), vec3(1, 0, 0), c, bump, ao);
	if (w.z > 0.02) lay(at.xy, dx.xy, dy.xy, w.z, vec3(1, 0, 0), vec3(0, 1, 0), c, bump, ao);
	bump *= relief;

	// Edges: where the surface turns sharply (a bevel), or near a plain box's border.
	vec3 nx = dFdx(at_n);
	vec3 ny = dFdy(at_n);
	float px = max(length(dx), length(dy));
	float turn = max(length(nx) / max(length(dx), 1e-5), length(ny) / max(length(dy), 1e-5));
	float edge = smoothstep(90.0, 420.0, turn);
	vec3 d = box_half - abs(at);
	vec3 rim = clamp(1.0 - d / 0.0018, 0.0, 1.0) * (1.0 - abs(n)) * step(d, vec3(0.05));
	bump += sign(at) * rim * 0.8 * clamp(0.0018 / px, 0.0, 1.0);
	float near_border = max(rim.x, max(rim.y, rim.z));
	edge = max(edge, near_border);
	float patchy = texture(grime_noise, at.zy * 1.3 + at.x * vec2(1.7, 0.9)).r;
	float worn = edge * smoothstep(0.62, 0.36, patchy + (c.a - 0.5) * 0.5) * wear;
	// Scratches in the finish.
	worn = max(worn, smoothstep(0.60, 0.72, c.g) * 0.35 * wear * metal);

	vec3 col = tint * mix(vec3(1.0), c.rgb * 2.0, detail);
	float rough = roughness + (c.a - 0.5) * detail + (patchy - 0.5) * 0.22;
	if (stipple > 0.0) {
		// Fades out before it's finer than the screen.
		float fine = clamp(0.0009 / px, 0.0, 1.0) * stipple;
		vec3 q = at * 1500.0;
		vec3 g = vec3(sin(q.y + 1.7 * sin(q.z * 0.71)), sin(q.z + 1.9 * sin(q.x * 0.83)), sin(q.x + 1.6 * sin(q.y * 0.77)));
		bump += g * 0.16 * fine;
	}
	col = mix(col, under, worn);
	rough = mix(rough, 0.34, worn * under_metal);
	// Oil and grime settle in the hollows.
	float grubby = smoothstep(0.5, 0.8, patchy) * (1.0 - worn);
	col *= mix(1.0, 0.88, grubby);

	ALBEDO = col;
	METALLIC = mix(metal, under_metal, worn);
	ROUGHNESS = clamp(rough, 0.34, 1.0);   // (smoother, a lamp behind the player shines back as a white spot)
	SPECULAR = 0.5;
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * (normalize(MODEL_NORMAL_MATRIX * (n + bump)) - normalize(MODEL_NORMAL_MATRIX * n)));
}
