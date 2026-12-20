shader_type canvas_item;
// Full-screen "you're hurt" effect: a cloudy blood stain creeps in from the
// screen edges, blurring and washing out the picture under it. Driven by
// damage_overlay.gd through `intensity` (0 = clear, 1 = nearly blacked out).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec3 blood_color : source_color = vec3(0.3, 0.012, 0.018);
uniform float cloud_scale = 3.2;       // size of the blotches
uniform float cloud_speed = 0.05;      // how fast they drift
uniform float max_blur = 2.0;          // screen mip level at full intensity

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float clouds(vec2 p) {
	float total = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 5; i++) {
		total += value_noise(p) * amp;
		p = p * 2.03 + vec2(1.7, 9.2);
		amp *= 0.5;
	}
	return total;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	// 0 in the middle, about 1 at the edges and 1.3 in the corners.
	float r = length((uv - 0.5) * vec2(1.0, 0.9)) * 2.0;
	vec2 cp = vec2(uv.x * aspect, uv.y) * cloud_scale;
	float n = clouds(cp + vec2(TIME * cloud_speed, -TIME * cloud_speed * 0.6));
	// The edge of the stain moves inwards as intensity rises.
	float reach = mix(1.35, 0.35, intensity);
	float mask = smoothstep(reach - 0.3, reach + 0.25, r + (n - 0.5) * 0.6);
	mask *= smoothstep(0.0, 0.08, intensity);

	vec2 px = SCREEN_PIXEL_SIZE * mask * 7.0;
	float lod = mask * max_blur;
	vec3 scene = (textureLod(screen_tex, uv + vec2(px.x, px.y * 0.5), lod).rgb
			+ textureLod(screen_tex, uv + vec2(-px.x * 0.5, px.y), lod).rgb
			+ textureLod(screen_tex, uv + vec2(-px.x, -px.y * 0.5), lod).rgb
			+ textureLod(screen_tex, uv + vec2(px.x * 0.5, -px.y), lod).rgb) * 0.25;
	float grey = dot(scene, vec3(0.299, 0.587, 0.114));
	scene = mix(scene, vec3(grey), intensity * 0.5);           // drained colour
	// Dark, thick blood where the clouds are dense; the scene shows through thinly.
	vec3 blood = blood_color * (0.5 + n * 0.8);
	vec3 stained = mix(scene * vec3(0.5, 0.22, 0.22), blood, 0.5 + n * 0.35);
	COLOR = vec4(mix(scene, stained, mask * 0.85), 1.0);
}
