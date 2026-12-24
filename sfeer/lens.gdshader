// The lens of an hour: the finished picture seen through an old camera. It
// stays sharp from edge to edge (texels are the look), darkens heavily toward
// the corners and has a fine grain. `uur.gd` sets the uniforms. The grade and
// the glow around lights belong to the Environment, which has the full
// brightness of the picture.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D picture : hint_screen_texture, filter_nearest, repeat_disable;
uniform float vignette : hint_range(0.0, 1.0) = 0.5;
uniform vec3 vignette_colour : source_color = vec3(0.012, 0.014, 0.03);
uniform float grain : hint_range(0.0, 0.2) = 0.03;
// Pictures per second of the grain; film runs at 24.
uniform float grain_speed : hint_range(0.0, 60.0) = 24.0;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 from_middle = (SCREEN_UV - 0.5) * 1.41421356;
	float out_there = length(from_middle);
	vec3 colour = texture(picture, SCREEN_UV).rgb;
	// The corners fall away in a curve, not a ramp: the middle stays clear.
	float dark = smoothstep(0.3, 1.05, out_there);
	colour = mix(colour, vignette_colour, vignette * dark * dark);
	// Two dice make a grain that is mostly faint. It shows most in the middle
	// tones, as on film, and hides the bands in a dark sky.
	vec2 pixel = floor(FRAGCOORD.xy);
	float still = mod(floor(TIME * grain_speed), 61.0);
	float speck = hash(vec3(pixel, still)) + hash(vec3(pixel, still + 71.0)) - 1.0;
	float light = dot(colour, vec3(0.299, 0.587, 0.114));
	colour += speck * grain * (0.35 + 2.0 * light * (1.0 - light));
	COLOR = vec4(colour, 1.0);
}
