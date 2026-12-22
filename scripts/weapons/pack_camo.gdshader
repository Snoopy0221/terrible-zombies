shader_type spatial;
// The Pack-a-Punch finish, drawn over a gun's own materials (PackCamo): black
// lacquer with a gold harlequin inlay and card suits, and a glow that runs along it.
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec3 lacquer : source_color = vec3(0.035, 0.005, 0.02);
uniform vec3 inlay : source_color = vec3(1.0, 0.68, 0.22);
uniform vec3 glow : source_color = vec3(1.0, 0.12, 0.2);
uniform float cell = 0.034;          // metres across one diamond
// The mesh's own size in the world: keeps the pattern the same size on every part and gun.
instance uniform vec3 part_scale = vec3(1.0);

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = VERTEX * part_scale;
	facing = abs(NORMAL / max(part_scale, vec3(0.0001)));
}

float heart(vec2 p) {
	p.x = abs(p.x);
	p.y += 0.06;
	float lobes = length(p - vec2(0.09, 0.06)) - 0.1;
	float tip = max(abs(p.x) * 0.75 + (-p.y) * 0.66 - 0.15, p.y - 0.06);
	return min(lobes, tip);
}

// x: the inlay, y: the suits inside the diamonds
vec2 pattern(vec2 uv) {
	vec2 p = uv / vec2(cell, cell * 1.45);
	vec2 d = vec2(p.x + p.y, p.x - p.y);
	vec2 f = abs(fract(d) - 0.5);
	float edge = 0.5 - max(f.x, f.y);
	float aa = fwidth(d.x) + 0.001;
	float lines = 1.0 - smoothstep(0.035, 0.035 + aa, edge);
	vec2 id = floor(d);
	vec2 q = fract(d) - 0.5;
	vec2 local = vec2(q.x + q.y, q.x - q.y) * 0.5 * vec2(1.0, 1.45);
	float turn = mod(id.x + id.y, 2.0);
	float shape = turn < 0.5 ? heart(local) : (abs(local.x) * 1.3 + abs(local.y) - 0.17);
	float suit = 1.0 - smoothstep(0.0, aa * 0.6, shape);
	float far = smoothstep(0.25, 0.7, aa);   // too fine to see: fade it out, don't shimmer
	return mix(vec2(lines, suit), vec2(0.12, 0.06), far);
}

void fragment() {
	vec2 uv = facing.x > facing.y && facing.x > facing.z ? at.zy : (facing.y > facing.z ? at.zx : at.xy);
	vec2 k = pattern(uv);
	float gold = max(k.x, k.y * 0.9);
	float run = pow(0.5 + 0.5 * sin(at.z * 22.0 + TIME * 2.6), 6.0);
	ALBEDO = mix(lacquer, inlay, gold);
	METALLIC = mix(0.2, 0.85, gold);
	ROUGHNESS = mix(0.22, 0.3, gold);
	EMISSION = inlay * k.x * 0.05 + glow * (k.y * (0.25 + 1.3 * run) + k.x * run * 0.35);
	ALPHA = mix(0.72, 0.96, gold);
}
