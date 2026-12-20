// The dusk sky in the pixel look: a banded gradient from indigo overhead to
// a peach band at the horizon, chunky clouds lit from below by the low sun,
// a few stars and a glow where the sun sets. Nothing here moves with TIME,
// so the sky's reflections are made once and not again every frame.
shader_type sky;
render_mode use_debanding;

group_uniforms kleuren;
uniform vec3 zenith : source_color = vec3(0.07, 0.10, 0.20);
uniform vec3 high : source_color = vec3(0.16, 0.27, 0.46);
uniform vec3 low : source_color = vec3(0.50, 0.47, 0.60);
uniform vec3 horizon : source_color = vec3(0.98, 0.62, 0.40);
// The horizon on the side away from the sun: rose and violet.
uniform vec3 horizon_far : source_color = vec3(0.42, 0.46, 0.62);
uniform vec3 ground : source_color = vec3(0.16, 0.16, 0.24);
uniform float brightness : hint_range(0.0, 4.0) = 0.85;

group_uniforms zon;
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.58, 0.30);
uniform float sun_glow : hint_range(0.0, 8.0) = 1.4;
uniform float sun_glow_width : hint_range(0.01, 2.0) = 0.35;
// The disc itself, above 1.0 so it blooms.
uniform float sun_disc : hint_range(0.0, 20.0) = 4.0;
uniform float sun_disc_size : hint_range(0.0, 0.2) = 0.035;

group_uniforms wolken;
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.55, 0.38);
uniform vec3 cloud_dark : source_color = vec3(0.20, 0.23, 0.36);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.45;
uniform float cloud_scale = 0.9;
uniform vec2 cloud_offset = vec2(0.0, 0.0);
// Cloud pixels per radian: higher is finer.
uniform float cloud_pixels = 90.0;
// Height (sine of the angle) above which there are no clouds.
uniform float cloud_top : hint_range(0.05, 1.0) = 0.55;

group_uniforms sterren;
uniform float star_density : hint_range(0.0, 0.05) = 0.004;
uniform float star_brightness : hint_range(0.0, 4.0) = 1.4;

group_uniforms pixel;
// How many bands the gradient is cut into, and how far they dither.
uniform float bands = 14.0;
uniform float dither : hint_range(0.0, 1.0) = 0.8;
// How much of each band, around its edge, is dithered.
uniform float dither_width : hint_range(0.01, 1.0) = 0.3;
// Sky pixels per radian.
uniform float sky_pixels = 200.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += noise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

float bayer4(vec2 cell) {
	ivec2 c = ivec2(mod(cell, 4.0));
	int i = c.x + c.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

// Bands are cut in a gamma-like space so the dark sky gets as many as the bright.
vec3 banded(vec3 col, float threshold) {
	vec3 scaled = sqrt(max(col, vec3(0.0))) * bands;
	vec3 edge = smoothstep(0.5 - dither_width * 0.5, 0.5 + dither_width * 0.5, fract(scaled));
	vec3 b = (floor(scaled) + step(threshold, edge)) / bands;
	return b * b;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	// A grid on the sky so the bands and dither stay put when you turn.
	float az = atan(dir.x, dir.z);
	float el = asin(clamp(dir.y, -1.0, 1.0));
	vec2 cell = floor(vec2(az * cos(el), el) * sky_pixels);
	float threshold = mix(0.5, bayer4(cell), dither);

	vec3 sun_dir = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(0.68, 0.19, 0.71));
	vec2 sun_flat = normalize(sun_dir.xz + vec2(0.0001));
	float toward_sun = dot(normalize(dir.xz + vec2(0.0001)), sun_flat) * 0.5 + 0.5;

	float h = max(dir.y, 0.0);
	vec3 rim = mix(horizon_far, horizon, smoothstep(0.1, 1.0, toward_sun));
	vec3 col = mix(rim, low, smoothstep(0.0, 0.12, h));
	col = mix(col, high, smoothstep(0.08, 0.45, h));
	col = mix(col, zenith, smoothstep(0.4, 1.0, h));
	col = mix(col, ground, smoothstep(0.0, -0.08, dir.y));

	// Glow around the setting sun, widest along the horizon.
	float sun_angle = acos(clamp(dot(dir, sun_dir), -1.0, 1.0));
	float glow = exp(-sun_angle / sun_glow_width) * (1.0 - smoothstep(0.0, 0.5, h) * 0.6);
	col += sun_glow_color * glow * sun_glow * 0.35;

	// Stars, overhead and away from the sun only.
	vec2 star_cell = floor(vec2(az * cos(el), el) * sky_pixels);
	float star = step(1.0 - star_density, hash(star_cell));
	float star_fade = smoothstep(0.25, 0.7, h) * (1.0 - smoothstep(0.5, 1.0, toward_sun) * 0.7);
	col += vec3(0.85, 0.9, 1.0) * star * star_fade * star_brightness * (0.5 + hash(star_cell + 3.1));

	// Clouds on a flat layer, cut into chunky cells, lit from below.
	if (dir.y > 0.01) {
		// Cut on the sky grid first, so cloud pixels are the same size everywhere.
		vec2 q = (floor(vec2(az, el) * cloud_pixels) + 0.5) / cloud_pixels;
		vec3 qdir = vec3(sin(q.x) * cos(q.y), sin(q.y), cos(q.x) * cos(q.y));
		vec2 p = qdir.xz / (qdir.y + 0.08) * cloud_scale + cloud_offset;
		float n = fbm(p);
		float cover = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.18, n + (threshold - 0.5) * 0.06);
		// Thicker underside lit by the sun near the horizon.
		float under = clamp((n - fbm(p + sun_flat * 0.25)) * 6.0 + 0.5, 0.0, 1.0);
		vec3 lit = mix(cloud_dark, cloud_lit, under * (0.35 + 0.65 * toward_sun) * (1.0 - smoothstep(0.0, 0.6, h) * 0.5));
		lit += sun_glow_color * glow * sun_glow * 0.25;
		// A low bank of clouds: thin at the horizon, gone overhead.
		float fade = smoothstep(0.01, 0.1, dir.y) * (1.0 - smoothstep(cloud_top * 0.5, cloud_top, dir.y));
		col = mix(col, lit, cover * fade);
	}

	col = banded(col, threshold) * brightness;
	// The disc, unbanded so it stays round and bright enough to bloom.
	col += sun_glow_color * sun_disc * (1.0 - smoothstep(sun_disc_size * 0.8, sun_disc_size, sun_angle));
	COLOR = col;
}
