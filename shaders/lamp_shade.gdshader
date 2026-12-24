shader_type spatial;
render_mode cull_disabled;
// A cloth lamp shade with the bulb showing through it: brightest where the bulb is, darker
// towards the rims, the wires and pleats across it. COLOR.rgb is the cloth (sRGB); CUSTOM0.y
// is how far up the shade (0..1) and w how bright the bulb is (0: dead).
#include "res://shaders/surface.gdshaderinc"

varying vec3 at;
varying flat vec3 cloth;
varying flat float lit;
varying vec3 world_at;

void vertex() {
	at = CUSTOM0.xyz;
	lit = CUSTOM0.w;
	cloth = to_linear(COLOR.rgb);
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float turn = atan(at.z, at.x);
	float pleat = 0.5 + 0.5 * sin(turn * 28.0);
	float near = 1.0 - smoothstep(14.0, 40.0, fwidth(turn) * 28.0 * 10.0);
	float stain = dirt_at(world_at * 3.0, vec3(0.6, 0.0, 0.6));
	vec3 col = cloth * mix(1.0, 0.72 + 0.35 * pleat, near) * mix(1.0, 0.55, stain);
	float rim = max(smoothstep(0.07, 0.03, at.y), smoothstep(0.93, 0.97, at.y));
	float h = at.y - 0.42;
	float bulb = exp(-h * h * 9.0) * (0.55 + 0.45 * abs(NORMAL.z));
	if (!FRONT_FACING) {
		bulb = 1.5;
	}
	ALBEDO = mix(col, col * 0.45, rim);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	EMISSION = col * vec3(1.0, 0.66, 0.36) * lit * (0.10 + bulb) * mix(1.0, 0.25, rim);
}
