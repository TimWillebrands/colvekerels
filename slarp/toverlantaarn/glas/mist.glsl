// Where the boxes of the mist lie: thin near the eye, thick further off.
#define MIST_SIZE vec3(textureSize(volumes[F.mist_sum], 0))
float mist_far_at(float slice) { return F.mist_far * slice * slice; }
float mist_slice_at(float far) { return sqrt(clamp(far / F.mist_far, 0.0, 1.0)); }
// Where the middle of a box in a grid of this size was a frame ago, if that was in view.
bool box_before(ivec3 at, vec3 size, out vec3 back) {
	vec3 middle = F.eye + way((vec2(at.xy) + 0.5) / size.xy) * mist_far_at((float(at.z) + 0.5) / size.z);
	float then = dot(middle - F.eye_before, F.ahead_before);
	back = vec3(on_screen_before(middle), mist_slice_at(then));
	return F.fresh_out == 0u && then > 0.0 && all(greaterThan(back, vec3(0.0))) && all(lessThan(back, vec3(1.0)));
}
