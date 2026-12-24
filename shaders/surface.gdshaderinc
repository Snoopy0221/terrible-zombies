// What the casino's furniture, trim and walls are made of: wood, metal, marble, cloth...
// The sheets are layers of a texture array, one per kind (art/make_surfaces.py; the
// order is Surfaces.KINDS in scripts/dev/casino_surfaces.gd). They only hold how the
// surface varies, so any colour can be any kind.

uniform sampler2DArray surface_color : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_shape : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime_noise : hint_default_white, filter_linear_mipmap, repeat_enable;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// Big soft patches of dirt over everything, so no two spots are alike.
float dirt_at(vec3 at, vec3 n) {
	vec3 s = abs(n);
	// Flat things by the way they face; round ones slantwise, so nothing smears or shows a seam.
	vec2 q = s.x > 0.95 ? at.zy + 13.0 : s.z > 0.95 ? at.xy + 5.0 : s.y > 0.95 ? at.xz : vec2(at.x + at.y * 0.8, at.z - at.y * 0.8);
	float a = texture(grime_noise, q * 0.11).r;
	float b = texture(grime_noise, q.yx * 0.43 + 0.3).r;
	return smoothstep(0.42, 0.85, a * 0.6 + b * 0.4);
}
