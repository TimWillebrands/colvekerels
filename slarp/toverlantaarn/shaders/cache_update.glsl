// Updates the points of the irradiance cache that cache_evict.comp listed, with the sun,
// one light by importance sampling, and two rays for the indirect light, or one to economise. A point keeps the
// running average over the frames.

void main() {
	CacheArgs args = CacheArgs(F.cache_args);
	uint i = gl_GlobalInvocationID.x;
	if (i >= args.count) {
		return;
	}
	uint slot = UintBuffer(F.cache_update_list).at[i];
	seed_rng(uvec2(slot, 77u), 5u);
	CachePoint p = CachePointBuffer(F.cache_points).at[slot];
	vec3 normal = octa_decode(p.normal);
	vec3 origin = offset_origin(p.position, normal);
	vec3 light = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		vec3 arriving = vec3(0.0);
		ShadowRay r;
		PointLight l;
		float weight;
		if (k == 0) {
			arriving = sun_light(p.position) * max(dot(normal, F.sun_dir), 0.0);
			r = ray_to_sun(origin, rand2());
		} else if (sample_light(origin, normal, false, rand(), l, weight)) {
			vec3 to = l.position - origin;
			float dist = length(to);
			arriving = min(l.colour * attenuation(dist, l) * max(dot(normal, to / dist), 0.0) * weight, vec3(24.0));
			r = ray_to_light(origin, l, rand2());
		}
		if (max_component(arriving) > 0.0) {
#ifdef SHADOW_MAPS
			light += arriving * (k == 0 ? sun_map_arrives(p.position, normal, rand2()) : light_map_arrives(l, p.position, normal, rand2()));
#else
			light += arrives(r) ? arriving : vec3(0.0);
#endif
		}
	}
	vec4 history = Vec4Buffer(F.cache_irradiance).at[slot];
	int rays = F.economy == 0u ? 2 : 1;
	if (F.cached_bounce != 0u && history.w < 3.0) {
		rays = 4;		// the pixels see this light, so a new point has to be right soon
	}
	Bounce bounce = Bounce(vec3(0.0), vec3(0.0));
	cache_coarseness = F.cached_bounce != 0u ? 4.0 : 1.0;
	for (int r = 0; r < rays; r++) {
		float dist;
		vec3 dir = sample_cosine_hemisphere(normal, rand2()), arriving = trace_radiance(origin, dir, 0.2, false, dist) / float(rays);
		bounce.light += arriving;
		bounce.from += dir * (luminance(arriving) / max(dot(dir, normal), 0.2));
	}
	light += bounce.light;
	float count = min(history.w + 1.0, 48.0);
	if (F.cached_bounce != 0u) {
		Bounce before = load_bounce(int(slot));
		store_bounce(slot, Bounce(mix(before.light, bounce.light, 1.0 / count), mix(before.from, bounce.from, 1.0 / count)));
	}
	Vec4Buffer(F.cache_irradiance).at[slot] = vec4(mix(history.rgb, light, 1.0 / count), count);
}
