// The indirect light over the frames, for final_gather.comp and cached_bounce.comp.

// What a pixel had in the previous frame, and over how many frames in the alpha: 0 when its
// surface was not in view.
vec4 indirect_history(ivec2 pixel, Surface s) {
	vec2 uv = (vec2(pixel) + 0.5) / vec2(F.render_size);
	vec2 prev_uv = uv + FETCH(motion_vectors, pixel).xy;
	vec4 history = vec4(0.0);
	float history_weight = 0.0;
	bool in_view = F.reset_history == 0u && all(greaterThan(prev_uv, vec2(0.0))) && all(lessThan(prev_uv, vec2(1.0)));
	// The view depth that this position had in the previous frame.
	float expected = dot(s.position - F.prev_camera_pos, F.prev_camera_forward);
	if (in_view) {
		vec2 q = prev_uv * vec2(F.render_size) - 0.5;
		ivec2 first = ivec2(floor(q));
		vec2 g = fract(q);
		for (int i = 0; i < 4; i++) {
			ivec2 o = ivec2(i & 1, i >> 1);
			ivec2 tap = first + o;
			if (!history_matches(tap, expected, s.geometric_normal)) {
				continue;
			}
			float w = (o.x == 1 ? g.x : 1.0 - g.x) * (o.y == 1 ? g.y : 1.0 - g.y);
			history += FETCH(prev_indirect, tap) * w;
			history_weight += w;
		}
	}
	// At a silhouette all four bilinear taps may lie on another surface. A tap a bit further
	// off that does lie on this one is better than starting over from one ray.
	if (in_view && history_weight <= 0.05) {
		history = vec4(0.0);
		history_weight = 0.0;
		ivec2 middle = ivec2(floor(prev_uv * vec2(F.render_size)));
		for (int i = 0; i < 9; i++) {
			ivec2 tap = middle + ivec2(i % 3 - 1, i / 3 - 1);
			if (history_matches(tap, expected, s.geometric_normal)) {
				history += FETCH(prev_indirect, tap);
				history_weight += 1.0;
			}
		}
	}
	return history_weight > 0.05 ? history / history_weight : vec4(0.0);
}
// The running average with what this frame found, over 20 frames at most.
vec4 with_history(ivec2 pixel, Surface s, vec3 light) {
	vec4 history = indirect_history(pixel, s);
	float count = history.a > 0.0 ? min(history.a + 1.0, 20.0) : 1.0;
	if (count > 1.0) {
		light = mix(history.rgb, light, 1.0 / count);
	}
	return vec4(max(light, vec3(0.0)), count);
}
