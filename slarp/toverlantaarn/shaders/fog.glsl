// The froxel grid of the fog. Its slices are thin near the camera and thicker further away.
#define FOG_SIZE vec3(textureSize(textures_3d[F.fog_integrated], 0))
float fog_depth(float slice) { return F.fog_far * slice * slice; }
float fog_slice(float depth) { return sqrt(clamp(depth / F.fog_far, 0.0, 1.0)); }
// fog_ground.comp maps the ground around the origin of the level: metres, and texels too.
const float GROUND_MAP_SIZE = 256.0;
// The height that the mist lies on at a world position.
float mist_level(vec2 at) { return SAMPLE(fog_ground, at / GROUND_MAP_SIZE + 0.5).g; }
// The uvw that the centre of a froxel had in the previous frame. False when that was out of
// view.
bool froxel_prev_uvw(ivec3 at, vec3 size, out vec3 prev_uvw) {
	vec3 centre = F.camera_pos + view_ray((vec2(at.xy) + 0.5) / size.xy) * fog_depth((float(at.z) + 0.5) / size.z);
	float prev_depth = dot(centre - F.prev_camera_pos, F.prev_camera_forward);
	prev_uvw = vec3(world_to_prev_uv(centre), fog_slice(prev_depth));
	return F.reset_output_history == 0u && prev_depth > 0.0 && all(greaterThan(prev_uvw, vec3(0.0))) && all(lessThan(prev_uvw, vec3(1.0)));
}
