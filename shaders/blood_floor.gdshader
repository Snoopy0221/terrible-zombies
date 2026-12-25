shader_type spatial;
// Blood that is part of the map: pools, drag marks, footprints and spatter, each a flat square
// cut out of one sheet (assets/textures/zombies/make_blood.py). Wet and dark where it is deep,
// dried brown at the rim. Blood spilt in play is Gore's decals, from the same pictures.

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic;       // blood_floor.png
uniform sampler2D shape : filter_linear_mipmap_anisotropic;                     // blood_floor_n.png

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 c = texture(sheet, UV);
	vec3 s = texture(shape, UV).rgb;
	// (alpha is how far in from the edge it is, so the edge stays sharp however close)
	ALPHA = clamp((c.a - 0.5) * 8.0 + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = c.rgb * (0.8 + 0.35 * sin(at.x * 1.7 + sin(at.z * 1.3)));
	NORMAL_MAP = vec3(s.xy, 1.0);
	NORMAL_MAP_DEPTH = mix(1.0, 0.4, smoothstep(0.22, 0.45, s.b));
	// What is thin or dry must not mirror the lamps: on a dark rug it would show up pale.
	float dry = smoothstep(0.22, 0.45, s.b);
	ROUGHNESS = mix(s.b, 1.0, dry);
	SPECULAR = mix(0.45, 0.0, dry);
}
