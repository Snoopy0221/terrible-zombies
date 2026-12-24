shader_type spatial;
render_mode depth_draw_never;
// Something spilt on a floor: shallow, with a ragged edge that thins out to a damp patch, and
// a mirror in the middle of it. COLOR.rgb is its colour (sRGB); CUSTOM0 is xyz where in it
// (m) and w its radius.
#include "res://shaders/surface.gdshaderinc"

varying vec3 at;
varying vec3 world_at;
varying flat vec3 tone;
varying flat float wide;

void vertex() {
	at = CUSTOM0.xyz;
	wide = CUSTOM0.w;
	tone = to_linear(COLOR.rgb);
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rag = texture(grime_noise, world_at.xz * 0.35).r * 0.65 + texture(grime_noise, world_at.xz * 1.6 + 0.2).r * 0.35;
	float in_it = 1.0 - length(at.xz) / wide - (rag - 0.35) * 1.1;
	float damp = smoothstep(-0.02, 0.16, in_it);
	float wet = smoothstep(0.12, 0.24, in_it);
	ALBEDO = tone;
	ALPHA = damp * mix(0.42, 0.72, wet);
	ROUGHNESS = mix(0.75, 0.05, wet);
	SPECULAR = mix(0.2, 0.45, wet);
}
