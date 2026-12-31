// Denoises the reflections: over time for what stays, and over the neighbours for what is
// rough.

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	if (!in_bounds(pixel)) {
		return;
	}
	Surface s = load_surface(pixel);
	if (s.kind == SURFACE_SKY || s.kind == SURFACE_ROUGH) {
		STORE(reflection, pixel, vec4(0.0));
		return;
	}
	// Where the filter begins, and how far it steps. With a quarter of the reflections that is the
	// nearest pixel that has one, and from one of those to the next.
#ifdef QUARTER
	ivec2 beside = reflection_turn() - (pixel & 1);
	const int step_ = 2;
#else
	const ivec2 beside = ivec2(0);
	int step_ = s.roughness > 0.3 ? 2 : 1;
#endif
	vec4 current = FETCH(reflection_raw, min(pixel + beside, ivec2(F.render_size) - 1));
	vec3 mean = vec3(0.0), square = vec3(0.0), smoothed = vec3(0.0);
	float n = 0.0, weight = 0.0;
	float kernel_width = s.roughness < 0.1 ? 0.3 : 2.0 + s.roughness * 4.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			ivec2 tap = pixel + beside + ivec2(x, y) * step_;
#ifdef QUARTER
			vec2 away = 0.5 * vec2(tap - pixel);
			if (!in_bounds(tap)) {
				continue;
			}
#else
			vec2 away = vec2(x, y);
			tap = clamp(tap, ivec2(0), ivec2(F.render_size) - 1);
#endif
			vec4 params = FETCH(material_params, tap);
			if (uint(params.w * 255.0 + 0.5) != s.kind) {
				continue;
			}
			vec3 c = FETCH(reflection_raw, tap).rgb;
			mean += c;
			square += c * c;
			n += 1.0;
			float w = exp(-dot(away, away) / kernel_width) * exp(-abs(params.x - s.roughness) * 8.0)
					* exp(-abs(FETCH(depth, tap).x - s.depth) * 10.0 / s.depth);
			w /= 1.0 + luminance(c);
			smoothed += c * w;
			weight += w;
		}
	}
	mean /= max(n, 1.0);
	vec3 sigma = sqrt(max(square / max(n, 1.0) - mean * mean, vec3(0.0)));
	vec3 light = weight > 0.0 ? smoothed / weight : current.rgb;
	vec2 uv = (vec2(pixel) + 0.5) / vec2(F.render_size);
	// A sharp reflection moves like the virtual image behind the surface, so reproject that.
	vec3 view = normalize(s.position - F.camera_pos);
	vec2 prev_uv = s.roughness < 0.25 ? world_to_prev_uv(s.position + view * current.a) - world_to_uv(s.position + view * current.a) + uv : uv + FETCH(motion_vectors, pixel).xy;
	float count = 1.0;
	if (F.reset_history == 0u && all(greaterThan(prev_uv, vec2(0.0))) && all(lessThan(prev_uv, vec2(1.0)))) {
		vec4 history = SAMPLE(prev_reflection, prev_uv);
		float prev_depth = SAMPLE(prev_depth, prev_uv).x;
		if (history.a > 0.0 && abs(prev_depth - s.depth) < 0.1 * s.depth + 0.2) {
			count = min(history.a + 1.0, s.kind == SURFACE_WATER ? 8.0 : 20.0);
			// What a pixel only has from its neighbours counts for less than its own.
			light = mix(clamp(history.rgb, mean - sigma * 1.2, mean + sigma * 1.2), light, (beside == ivec2(0) ? 1.0 : 0.3) / count);
		}
	}
	STORE(reflection, pixel, vec4(light, count));
}
