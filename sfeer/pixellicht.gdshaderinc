// The light of the pixel look, shared by every lit surface: diffuse only,
// quantised into a few bands whose edges break up into an ordered dither on
// the texel grid of the surface, like hand-shaded pixel art.
//
// Include it and tell it in fragment() which texel the fragment is on:
// PIXEL_LIGHT_TEXEL(UV * texture size), or world position * pixels per metre.
// Where texels get smaller than screen pixels the dither fades out, so it
// does not shimmer in the distance.

// Number of light steps between dark and fully lit; 0 for smooth light.
uniform int light_bands : hint_range(0, 8) = 4;
// How wide the dithered zone at each band edge is: 0 hard edges, 1 a full
// ordered dither from band to band.
uniform float light_dither : hint_range(0.0, 1.0) = 0.35;

varying vec2 light_texel;
varying float light_detail;

#define PIXEL_LIGHT_TEXEL(t) light_texel = floor(t); light_detail = clamp(2.0 - length(fwidth(t)) / 1.4, 0.0, 1.0)

const float LIGHT_BAYER[16] = float[16](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0);

// x quantised into light_bands steps; the step edges are dithered on the
// texel grid. light_quantise(0) is 0 and light_quantise(1) is 1.
float light_quantise(float x) {
	x = clamp(x, 0.0, 1.0);
	if (light_bands <= 0) {
		return x;
	}
	ivec2 cell = ivec2(mod(light_texel, 4.0));
	float threshold = (LIGHT_BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0;
	float steps = float(light_bands);
	return floor(x * steps + mix(0.5, threshold, light_dither * light_detail)) / steps;
}

void light() {
	float n_dot_l = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// A face has one angle to the sun, so there is nothing to band there but
	// the shadow; the pools of lanterns and other near lights break into rings.
	float lit = LIGHT_IS_DIRECTIONAL
			? n_dot_l * light_quantise(ATTENUATION)
			: light_quantise(n_dot_l * ATTENUATION);
	DIFFUSE_LIGHT += lit * LIGHT_COLOR / PI;
}
