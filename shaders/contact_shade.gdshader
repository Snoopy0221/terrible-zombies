shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
// The darkness under and close round what stands on a floor, where hardly any light gets in:
// most lamps cast no shadow, and without it things seem to float. A patch of floor a little
// wider than the thing; CUSTOM0 is xy where on it and zw half the thing's own size (m).
uniform float dark : hint_range(0.0, 1.0) = 0.62;
uniform float reach = 0.30;      // m it carries past the thing

varying vec4 spot;

void vertex() {
	spot = CUSTOM0;
}

void fragment() {
	vec2 d = abs(spot.xy) - spot.zw + 0.06;
	float off = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
	float s = 1.0 - smoothstep(-0.05, reach, off);
	ALBEDO = vec3(0.0);
	ALPHA = dark * s * s;
}
