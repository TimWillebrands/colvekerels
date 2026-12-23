// The lens of an hour: the finished picture seen through a small film camera.
// It softens towards the edge of the screen, darkens there and has a fine
// grain. `uur.gd` sets the uniforms. The blur far away, the grade and the warm
// halation around lights belong to the Environment, which has the depth and
// the full brightness of the picture.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
// Pixels, at 1080 lines, that the corners are blurred.
uniform float edge_blur : hint_range(0.0, 12.0) = 3.0;
// Where the blur begins: 0 in the middle, 1 in the corner.
uniform float edge_start : hint_range(0.0, 1.0) = 0.55;
uniform float vignette : hint_range(0.0, 1.0) = 0.3;
uniform vec3 vignette_colour : source_color = vec3(0.05, 0.04, 0.06);
uniform float grain : hint_range(0.0, 0.2) = 0.03;
// Pictures per second of the grain; film runs at 24.
uniform float grain_speed : hint_range(0.0, 60.0) = 24.0;

const int TAPS = 8;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 from_middle = (SCREEN_UV - 0.5) * 1.41421356;
	float out_there = length(from_middle);
	vec3 colour = texture(picture, SCREEN_UV).rgb;
	float blur = edge_blur * smoothstep(edge_start, 1.0, out_there);
	if (blur > 0.2) {
		float radius = blur / 1080.0;
		vec2 aspect = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0);
		for (int i = 0; i < TAPS; i++) {
			// A sunflower: even over the disc, with no direction in it.
			float turn = float(i) * 2.39996323;
			vec2 tap = vec2(cos(turn), sin(turn)) * sqrt((float(i) + 0.5) / float(TAPS));
			colour += texture(picture, SCREEN_UV + tap * aspect * radius).rgb;
		}
		colour /= float(TAPS + 1);
	}
	colour = mix(colour, vignette_colour, vignette * smoothstep(0.35, 1.1, out_there));
	// Two dice make a grain that is mostly faint. It shows most in the middle
	// tones, as on film, and hides the bands in a dark sky.
	vec2 pixel = floor(FRAGCOORD.xy);
	float still = mod(floor(TIME * grain_speed), 61.0);
	float speck = hash(vec3(pixel, still)) + hash(vec3(pixel, still + 71.0)) - 1.0;
	float light = dot(colour, vec3(0.299, 0.587, 0.114));
	colour += speck * grain * (0.35 + 2.0 * light * (1.0 - light));
	COLOR = vec4(colour, 1.0);
}
