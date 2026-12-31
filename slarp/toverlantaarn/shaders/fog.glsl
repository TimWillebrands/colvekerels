// The froxel grid of the fog. Its slices are thin near the camera and thicker further away.
#define FOG_SIZE vec3(textureSize(textures_3d[F.fog_integrated], 0))
float fog_depth(float slice) { return F.fog_far * slice * slice; }
float fog_slice(float depth) { return sqrt(clamp(depth / F.fog_far, 0.0, 1.0)); }
// fog_ground.comp maps the ground around the origin of the level: metres, and texels too.
const float GROUND_MAP_SIZE = 256.0;
// The height that the mist lies on at a world position.
float mist_level(vec2 at) { return SAMPLE(fog_ground, at / GROUND_MAP_SIZE + 0.5).g; }
// An invocation of the passes over the froxels has four of them, one behind the other: this
// gives the `i`th. To economise only the first is lit in a frame, and the others keep what
// they had. So every froxel has its turn once in four frames, and no invocation waits for
// the rays of another.
ivec3 froxel_at(int i) {
	uvec3 id = gl_GlobalInvocationID;
	return ivec3(id.xy, id.z * 4u + ((uint(i) + id.x + 2u * id.y + F.frame_index) & 3u));
}
// The last slice that anybody sees of a column, in a grid of this size: something solid hides
// the rest. fog_reach.comp knows how far one can see. A pixel also looks at the froxels
// around it, so this counts the columns beside it, and one slice more.
int last_slice(ivec2 column, vec3 size) {
	ivec2 columns = ivec2(FOG_SIZE.xy), scale = columns / ivec2(size.xy);
	float reach = 0.0;
	for (int y = -1; y <= scale.y; y++) {
		for (int x = -1; x <= scale.x; x++) {
			reach = max(reach, FETCH(fog_reach, clamp(column * scale + ivec2(x, y), ivec2(0), columns - 1)).x);
		}
	}
	return int(ceil(fog_slice(reach) * size.z)) + 1;
}
// In the alpha of a froxel that nobody sees. It is so far below zero that a froxel which has
// only a little of it in its history is below zero too, and starts anew.
const float UNLIT = -10000.0;
// The uvw that the centre of a froxel had in the previous frame. False when that was out of
// view.
bool froxel_prev_uvw(ivec3 at, vec3 size, out vec3 prev_uvw) {
	vec3 centre = F.camera_pos + view_ray((vec2(at.xy) + 0.5) / size.xy) * fog_depth((float(at.z) + 0.5) / size.z);
	float prev_depth = dot(centre - F.prev_camera_pos, F.prev_camera_forward);
	prev_uvw = vec3(world_to_prev_uv(centre), fog_slice(prev_depth));
	return F.reset_output_history == 0u && prev_depth > 0.0 && all(greaterThan(prev_uvw, vec3(0.0))) && all(lessThan(prev_uvw, vec3(1.0)));
}
