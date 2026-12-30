// The sky: sfeer/lucht.gdshader, which Godot shows in the editor. The clouds drift here,
// because this sky is rendered every frame anyway.

float sky_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
vec3 sky_hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}
float sky_noise(vec2 p, float period) {
	vec2 cell = floor(p);
	vec2 at = fract(p);
	at = at * at * at * (at * (at * 6.0 - 15.0) + 10.0);
	float left = mod(cell.x, period), right = mod(cell.x + 1.0, period);
	return mix(mix(sky_hash(vec2(left, cell.y)), sky_hash(vec2(right, cell.y)), at.x),
			mix(sky_hash(vec2(left, cell.y + 1.0)), sky_hash(vec2(right, cell.y + 1.0)), at.x), at.y);
}
float cloud(vec2 p, Sky k) {
	float bend = sky_noise(p * vec2(1.0, 0.5) + vec2(3.0, 7.3), k.clouds_around);
	p += vec2(bend * 0.9, bend * 0.7);
	return sky_noise(p, k.clouds_around) * 0.56 + sky_noise(p * 2.0 + vec2(1.0, 3.1), k.clouds_around * 2.0) * 0.28
			+ sky_noise(p * 4.0 + vec2(2.0, 9.7), k.clouds_around * 4.0) * 0.16;
}
vec2 backdrop(vec3 dir, Sky k) { return vec2(atan(dir.x, dir.z) / TAU * k.clouds_around, log(max(dir.y, 0.0) + 0.14) / k.cloud_thickness); }
float stars(vec3 dir, Sky k) {
	vec3 cell = floor(dir * 22.0);
	vec3 chance = sky_hash3(cell);
	vec3 star = normalize(cell + 0.25 + 0.5 * sky_hash3(cell + 31.7));
	float away = length(dir - star) / (radians(k.star_size) * (0.5 + chance.y));
	return step(chance.x, k.star_amount) * exp(-away * away) * (0.12 + 0.88 * chance.z * chance.z * chance.z);
}
// `visible_sky`: with the disc of the sun or moon and the stars, which the lighting leaves
// out.
vec3 sky(vec3 dir, bool visible_sky) {
	Sky k = SKY;
	float up = max(dir.y, 0.0);
	float height = pow(up, 0.75);
	vec3 colour = mix(k.horizon_colour, k.middle_colour, smoothstep(0.0, k.middle_height, height));
	colour = mix(colour, k.top_colour, smoothstep(k.middle_height * 0.6, 1.0, height));
	float angle = degrees(acos(clamp(dot(dir, F.sun_dir), -1.0, 1.0)));
	float halo = exp(-angle / k.glow_size * 2.2);
	float azimuth_match = max(dot(normalize(dir.xz + 0.0001), normalize(F.sun_dir.xz + 0.0001)), 0.0);
	float haze = azimuth_match * azimuth_match * azimuth_match * exp(-up * 7.0) * 0.55;
	vec3 shine = k.glow_colour * k.glow_strength * (halo + haze);

	float coverage = 0.0;
	if (dir.y > 0.0 && k.cloud_cover * k.cloud_strength > 0.0) {
		vec2 p = backdrop(dir, k);
		vec2 to_light = backdrop(F.sun_dir, k) - p;
		to_light.x = sin(to_light.x / k.clouds_around * TAU) * k.clouds_around / TAU;
		vec2 offset = k.cloud_place + vec2(0.0, F.time * 0.004);
		float density = cloud(p + offset, k);
		float density_to_sun = cloud(p + offset + to_light / (length(to_light) + 0.4) * 0.4, k);
		float edge = 1.0 - k.cloud_cover;
		coverage = smoothstep(edge - k.cloud_softness, edge + k.cloud_softness, density * 1.5 - 0.25);
		float lit = clamp(0.5 + (density - density_to_sun) * 2.6, 0.0, 1.0);
		lit = clamp(lit * (0.45 + 0.9 * halo + 0.35 * azimuth_match) + (1.0 - coverage) * 0.35, 0.0, 1.0);
		vec3 cloud_colour = mix(k.cloud_shade_colour, k.cloud_lit_colour, lit) + shine * 0.45;
		coverage *= k.cloud_strength * smoothstep(0.0, 0.1, dir.y) * (1.0 - smoothstep(0.6, 0.92, dir.y));
		colour = mix(colour + shine, cloud_colour, coverage);
	} else {
		colour += shine;
	}
	colour *= k.brightness;
	colour = mix(colour, k.horizon_haze_colour, k.horizon_haze * exp(-up / k.horizon_haze_height));
	if (visible_sky) {
		if (dir.y > 0.0 && k.star_brightness > 0.0) {
			colour += k.star_colour * k.star_brightness * stars(dir, k) * (1.0 - coverage) * smoothstep(k.star_height, k.star_height + 0.35, height);
		}
		float disc = 1.0 - smoothstep(k.disc_size * 0.9, k.disc_size * 1.06, angle);
		if (k.crescent > 0.0 && disc > 0.0) {
			vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), F.sun_dir));
			vec3 shift = normalize(right + cross(F.sun_dir, right) * 0.5);
			vec3 shadow = normalize(F.sun_dir + shift * radians(k.disc_size) * mix(2.1, 0.25, k.crescent));
			disc *= smoothstep(k.disc_size * 0.9, k.disc_size * 1.1, degrees(acos(clamp(dot(dir, shadow), -1.0, 1.0))));
		}
		colour += k.disc_colour * k.disc_brightness * disc * (1.0 - coverage * 0.75);
	}
	float below = smoothstep(-0.03, -0.45, dir.y);
	colour = mix(colour, mix(k.ground_colour * k.brightness, k.horizon_haze_colour, k.horizon_haze), below);
	return visible_sky ? colour : colour * k.light_strength;
}
