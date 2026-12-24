// The sky of an hour (`uur.gd`): a painted backdrop. A gradient from the
// horizon to the top, a sun or a moon where the hour's light stands, with a
// wide soft glow around it, long bands of cloud lit from that side, and stars.
// It holds still on purpose: a sky that reads TIME is drawn anew every frame,
// with its ambient light and reflections.
shader_type sky;

group_uniforms Gradient;
uniform vec3 horizon_colour : source_color = vec3(0.96, 0.78, 0.5);
uniform vec3 middle_colour : source_color = vec3(0.72, 0.72, 0.68);
uniform vec3 top_colour : source_color = vec3(0.36, 0.48, 0.6);
// What lies under the horizon: the bounce from the ground.
uniform vec3 ground_colour : source_color = vec3(0.22, 0.2, 0.16);
// Where the middle colour lies, as a share of the way to the top.
uniform float middle_height : hint_range(0.02, 0.8) = 0.22;
uniform float brightness : hint_range(0.0, 4.0) = 1.0;
// How much more light it gives than it shows: raise it to open up the shade
// of a dark hour while the sky itself stays dark.
uniform float light_strength : hint_range(0.0, 8.0) = 1.0;

group_uniforms Haze;
// The mist that lies on the horizon: the hour's haze colour, so what stands
// far off in the fog fades into the sky instead of standing out against it.
uniform vec3 horizon_haze_colour : source_color = vec3(0.5, 0.55, 0.6);
// 0 none, 1 the horizon is all haze.
uniform float horizon_haze : hint_range(0.0, 1.0) = 0.0;
// How high it reaches: 0.05 is a low bank, 0.3 a third of the sky.
uniform float horizon_haze_height : hint_range(0.01, 0.6) = 0.08;

group_uniforms Sun;
// The colour of the disc and of the glow around it.
uniform vec3 disc_colour : source_color = vec3(1.0, 0.92, 0.72);
uniform float disc_brightness : hint_range(0.0, 16.0) = 5.0;
// Radius in degrees; the real sun is 0.27, a painted one is larger.
uniform float disc_size : hint_range(0.0, 8.0) = 1.8;
// 0 a full disc, 1 the thinnest crescent.
uniform float crescent : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glow_colour : source_color = vec3(1.0, 0.72, 0.36);
uniform float glow_strength : hint_range(0.0, 4.0) = 0.7;
// How far the glow reaches, in degrees.
uniform float glow_size : hint_range(1.0, 90.0) = 28.0;

group_uniforms Clouds;
uniform vec3 cloud_lit_colour : source_color = vec3(1.0, 0.8, 0.55);
uniform vec3 cloud_shade_colour : source_color = vec3(0.55, 0.52, 0.56);
// How much of the sky they take, and how much they hide of it.
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.5;
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.8;
// How many clouds stand side by side around the whole horizon.
uniform int clouds_around : hint_range(2, 40) = 11;
// How thick a band is: larger is fewer, heavier bands above each other.
uniform float cloud_thickness : hint_range(0.05, 2.0) = 0.36;
uniform float cloud_softness : hint_range(0.02, 0.6) = 0.22;
// Another number is another sky.
uniform vec2 cloud_place = vec2(0.0);

group_uniforms Stars;
uniform vec3 star_colour : source_color = vec3(0.85, 0.9, 1.0);
uniform float star_brightness : hint_range(0.0, 8.0) = 0.0;
// The share of the places for a star that has one.
uniform float star_amount : hint_range(0.0, 1.0) = 0.3;
// Radius in degrees.
uniform float star_size : hint_range(0.02, 1.0) = 0.16;
// How high above the horizon they begin, as a share of the way to the top.
uniform float star_height : hint_range(0.0, 1.0) = 0.1;

const float STAR_CELLS = 22.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// `around` is the number of cells after which it repeats in x, so that the
// painting meets itself behind the back.
float noise(vec2 p, float around) {
	vec2 cell = floor(p);
	vec2 at = fract(p);
	at = at * at * at * (at * (at * 6.0 - 15.0) + 10.0);
	float left = mod(cell.x, around);
	float right = mod(cell.x + 1.0, around);
	return mix(mix(hash(vec2(left, cell.y)), hash(vec2(right, cell.y)), at.x),
			mix(hash(vec2(left, cell.y + 1.0)), hash(vec2(right, cell.y + 1.0)), at.x), at.y);
}

// Three octaves, no more: a brush, not a photograph.
float cloud(vec2 p) {
	float around = float(clouds_around);
	float bend = noise(p * vec2(1.0, 0.5) + vec2(3.0, 7.3), around);
	p += vec2(bend * 0.9, bend * 0.7);
	return noise(p, around) * 0.56 + noise(p * 2.0 + vec2(1.0, 3.1), around * 2.0) * 0.28
			+ noise(p * 4.0 + vec2(2.0, 9.7), around * 4.0) * 0.16;
}

// Where a direction lies on the painted backdrop: around it and up it. The
// bands crowd together towards the horizon.
vec2 backdrop(vec3 dir) {
	return vec2(atan(dir.x, dir.z) / TAU * float(clouds_around),
			log(max(dir.y, 0.0) + 0.14) / cloud_thickness);
}

float stars(vec3 dir) {
	vec3 at = dir * STAR_CELLS;
	vec3 cell = floor(at);
	vec3 dice = hash3(cell);
	// Kept off the walls of its cell, so no star is cut.
	vec3 star = normalize(cell + 0.25 + 0.5 * hash3(cell + 31.7));
	float size = radians(star_size) * (0.5 + dice.y);
	float away = length(dir - star) / size;
	return step(dice.x, star_amount) * exp(-away * away) * (0.12 + 0.88 * dice.z * dice.z * dice.z);
}

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	float height = pow(up, 0.75);
	vec3 colour = mix(horizon_colour, middle_colour, smoothstep(0.0, middle_height, height));
	colour = mix(colour, top_colour, smoothstep(middle_height * 0.6, 1.0, height));

	vec3 to_sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, -1.0, 0.0);
	float angle = degrees(acos(clamp(dot(dir, to_sun), -1.0, 1.0)));
	float halo = exp(-angle / glow_size * 2.2);
	// The glow spreads along the horizon, as in haze.
	float along = max(dot(normalize(dir.xz + 0.0001), normalize(to_sun.xz + 0.0001)), 0.0);
	float haze = along * along * along * exp(-up * 7.0) * 0.55;
	vec3 shine = glow_colour * glow_strength * (halo + haze);

	float veil = 0.0;
	if (dir.y > 0.0 && cloud_cover * cloud_strength > 0.0) {
		vec2 p = backdrop(dir);
		// Towards the light, around and up; the sine has no jump behind the back.
		vec2 to_light = backdrop(to_sun) - p;
		to_light.x = sin(to_light.x / float(clouds_around) * TAU) * float(clouds_around) / TAU;
		float here = cloud(p + cloud_place);
		float sunward = cloud(p + cloud_place + to_light / (length(to_light) + 0.4) * 0.4);
		float edge = 1.0 - cloud_cover;
		veil = smoothstep(edge - cloud_softness, edge + cloud_softness, here * 1.5 - 0.25);
		// The side towards the sun and the thin edges take its light.
		float lit = clamp(0.5 + (here - sunward) * 2.6, 0.0, 1.0);
		lit = clamp(lit * (0.45 + 0.9 * halo + 0.35 * along) + (1.0 - veil) * 0.35, 0.0, 1.0);
		vec3 paint = mix(cloud_shade_colour, cloud_lit_colour, lit) + shine * 0.45;
		veil *= cloud_strength * smoothstep(0.0, 0.1, dir.y) * (1.0 - smoothstep(0.6, 0.92, dir.y));
		colour = mix(colour + shine, paint, veil);
	} else {
		colour += shine;
	}
	colour *= brightness;
	colour = mix(colour, horizon_haze_colour, horizon_haze * exp(-up / horizon_haze_height));

	// The disc and the stars are for the eye only. In the ambient light and the
	// reflections they would be sparks, and the disc's light is the sun's own.
	if (!AT_CUBEMAP_PASS) {
		if (dir.y > 0.0 && star_brightness > 0.0) {
			colour += star_colour * star_brightness * stars(dir) * (1.0 - veil)
					* smoothstep(star_height, star_height + 0.35, height);
		}
		float disc = 1.0 - smoothstep(disc_size * 0.9, disc_size * 1.06, angle);
		if (crescent > 0.0 && disc > 0.0) {
			// The shadow is a second disc, shifted to the upper left.
			vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_sun));
			vec3 shift = normalize(right + cross(to_sun, right) * 0.5);
			vec3 shadow = normalize(to_sun + shift * radians(disc_size) * mix(2.1, 0.25, crescent));
			float in_shadow = degrees(acos(clamp(dot(dir, shadow), -1.0, 1.0)));
			disc *= smoothstep(disc_size * 0.9, disc_size * 1.1, in_shadow);
		}
		colour += disc_colour * disc_brightness * disc * (1.0 - veil * 0.75);
	}

	// Past the edge of a level the haze goes on for a while.
	float below = smoothstep(-0.03, -0.45, dir.y);
	COLOR = mix(colour, mix(ground_colour * brightness, horizon_haze_colour, horizon_haze), below);
	if (AT_CUBEMAP_PASS) {
		COLOR *= light_strength;
	}
}
