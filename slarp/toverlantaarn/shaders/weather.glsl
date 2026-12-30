// The weather of the hour (sfeer/uur.gd, "Weather"): one wind. It bends the plants
// (wind.comp), moves the cloud shadows and carries sand.

vec2 wind_direction() {
	float a = radians(HOUR.wind_direction);
	return vec2(sin(a), cos(a));
}
// A world position (x and z) in metres along the wind and across it.
vec2 along_wind(vec2 at) {
	vec2 w = wind_direction();
	return vec2(dot(at, w), dot(at, vec2(-w.y, w.x)));
}
// How hard it blows here, in metres per second. Gusts are fronts that lie across the
// wind and roll with it over the land.
float wind_at(vec2 at, float time) {
	Hour hour = HOUR;
	vec2 p = along_wind(at) - vec2(hour.wind * time, 0.0);
	float front = value_noise(p / vec2(13.0, 34.0)) * 0.65 + value_noise(p / vec2(5.0, 11.0) + 7.0) * 0.35;
	return hour.wind * mix(1.0, 1.9 * smoothstep(0.25, 0.75, front), hour.gusts);
}
// Cloud shadows: the share of the sun that reaches a position. They are projected along the
// direction of the sun, so they lean over what stands high in them.
float cloud_shadow(vec3 position) {
	Hour hour = HOUR;
	if (hour.cloud_shade <= 0.0) {
		return 1.0;
	}
	// High up it blows no slower, but what is far off seems slow: so half the wind.
	vec2 p = position.xz - F.sun_dir.xz / max(F.sun_dir.y, 0.1) * position.y - wind_direction() * hour.wind * 0.5 * F.time;
	p /= hour.cloud_size;
	p += (vec2(value_noise(p * 1.3 + 11.0), value_noise(p * 1.3 + 47.0)) - 0.5) * 0.7;
	float thick = value_noise(p) * 0.62 + value_noise(p * 2.3 + 5.0) * 0.26 + value_noise(p * 5.1 + 9.0) * 0.12;
	float edge = mix(0.78, 0.3, SKY.cloud_cover);
	return 1.0 - hour.cloud_shade * smoothstep(edge - 0.1, edge + 0.1, thick);
}
// Sand that the wind drives over the ground: how much of the ground it hides here, 0 to 1.
// It comes in ribbons along the wind that wander, tear and join, and a gust brings more of
// them. `footprint` is the size of a pixel in metres: detail finer than that is left out.
float sand_over(vec2 at, float footprint) {
	Hour hour = HOUR;
	if (hour.sand <= 0.0 || hour.wind <= 0.0) {
		return 0.0;
	}
	vec2 p = along_wind(at);
	float gust = wind_at(at, F.time) / hour.wind;
	p.y += (value_noise(vec2(p.x * 0.09 - F.time * hour.wind * 0.04, p.y * 0.2)) - 0.5) * 2.4;
	// The sand is a little slower than the wind, and the fine threads run ahead of the wide.
	float broad = value_noise(vec2((p.x - F.time * hour.wind * 0.7) * 0.3, p.y * 2.3));
	float fine = value_noise(vec2((p.x - F.time * hour.wind * 0.95) * 0.9, p.y * 11.0) + 13.0);
	float dust = value_noise(vec2((p.x - F.time * hour.wind) * 1.9, p.y * 24.0) + 31.0);
	float threads = mix(broad * 0.5 + fine * 0.32 + dust * 0.18, broad * 0.5 + 0.25, smoothstep(0.03, 0.2, footprint));
	return hour.sand * 0.8 * smoothstep(0.5, 0.95, threads) * smoothstep(0.35, 1.6, gust);
}
