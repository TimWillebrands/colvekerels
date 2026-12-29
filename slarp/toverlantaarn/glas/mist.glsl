// Where the boxes of the mist lie: thin near the eye, thick further off.
#define MIST_SIZE vec3(textureSize(volumes[F.mist_sum], 0))
float mist_far_at(float slice) { return F.mist_far * slice * slice; }
float mist_slice_at(float far) { return sqrt(clamp(far / F.mist_far, 0.0, 1.0)); }
