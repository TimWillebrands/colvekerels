// The weather of the hour (sfeer/uur.gd, "Weather"): one wind. It bends the plants
// (wind.comp), drives the shade of the clouds over the land, and carries sand.

vec2 wind_way() {
	float a = radians(HOUR.wind_direction);
	return vec2(sin(a), cos(a));
}
// A place on the land in metres along the wind and across it.
vec2 along_wind(vec2 at) {
	vec2 w = wind_way();
	return vec2(dot(at, w), dot(at, vec2(-w.y, w.x)));
}
// How hard it blows here, in metres per second. Gusts are fronts that lie across the
// wind and roll with it over the land.
float wind_at(vec2 at, float time) {
	Hour hour = HOUR;
	vec2 p = along_wind(at) - vec2(hour.wind * time, 0.0);
	float front = soft_noise(p / vec2(13.0, 34.0)) * 0.65 + soft_noise(p / vec2(5.0, 11.0) + 7.0) * 0.35;
	return hour.wind * mix(1.0, 1.9 * smoothstep(0.25, 0.75, front), hour.gusts);
}
// The share of the sun that the clouds let through to a place. Their shade is what the
// sun throws of them on the land, so it leans over what stands high in it.
float through_clouds(vec3 place) {
	Hour hour = HOUR;
	if (hour.cloud_shade <= 0.0) {
		return 1.0;
	}
	// High up it blows no slower, but what is far off seems slow: so half the wind.
	vec2 p = place.xz - F.to_sun.xz / max(F.to_sun.y, 0.1) * place.y - wind_way() * hour.wind * 0.5 * F.time;
	p /= hour.cloud_size;
	p += (vec2(soft_noise(p * 1.3 + 11.0), soft_noise(p * 1.3 + 47.0)) - 0.5) * 0.7;
	float thick = soft_noise(p) * 0.62 + soft_noise(p * 2.3 + 5.0) * 0.26 + soft_noise(p * 5.1 + 9.0) * 0.12;
	float edge = mix(0.78, 0.3, SKY.cloud_cover);
	return 1.0 - hour.cloud_shade * smoothstep(edge - 0.1, edge + 0.1, thick);
}
// Sand that the wind drives over the ground: how much of the ground it hides here, 0 to
// 1. It comes in ribbons along the wind that wander, tear and join, and a gust brings
// more of them. `metres` is what one pixel takes: what is finer than that is left out.
float sand_over(vec2 at, float metres) {
	Hour hour = HOUR;
	if (hour.sand <= 0.0 || hour.wind <= 0.0) {
		return 0.0;
	}
	vec2 p = along_wind(at);
	float gust = wind_at(at, F.time) / hour.wind;
	p.y += (soft_noise(vec2(p.x * 0.09 - F.time * hour.wind * 0.04, p.y * 0.2)) - 0.5) * 2.4;
	// The sand is a little slower than the wind, and the fine threads run ahead of the wide.
	float wide = soft_noise(vec2((p.x - F.time * hour.wind * 0.7) * 0.3, p.y * 2.3));
	float fine = soft_noise(vec2((p.x - F.time * hour.wind * 0.95) * 0.9, p.y * 11.0) + 13.0);
	float dust = soft_noise(vec2((p.x - F.time * hour.wind) * 1.9, p.y * 24.0) + 31.0);
	float threads = mix(wide * 0.5 + fine * 0.32 + dust * 0.18, wide * 0.5 + 0.25, smoothstep(0.03, 0.2, metres));
	return hour.sand * 0.8 * smoothstep(0.5, 0.95, threads) * smoothstep(0.35, 1.6, gust);
}
