// Ray tracing without hardware for it: traverses the hierarchies that bvh.slarp builds, one of
// each mesh and three over the instances. The functions are those of tracing.glsl, which
// includes this.
layout(buffer_reference, scalar, buffer_reference_align = 16) readonly buffer NodeBuffer { uvec4 at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 16) readonly buffer TriangleBuffer { vec4 at[]; };

const uint LEAF = 0x80000000u;		// set in the number of a child that is a leaf
const uint OUTSIDE = 0xffffffffu;
// The most nodes that a ray can have waiting: bvh.slarp sees to it that a hierarchy needs no
// more than half of it, and a ray is in two of them. As `shared` memory the stacks would let
// fewer workgroups run at a time, which costs a tenth on a GTX and a third on an Intel GPU.
const uint STACK_SIZE = 64u;


vec4 bytes_of(uint n) { return vec4(n & 255u, (n >> 8u) & 255u, (n >> 16u) & 255u, n >> 24u); }
// 1 over a direction, without a division by zero.
vec3 slopes(vec3 dir) { return 1.0 / mix(dir, vec3(1e-20), lessThan(abs(dir), vec3(1e-20))); }

// What to do at a triangle.
const int CLOSEST = 0, ANY = 1, TRANSPARENT = 2, CLOSEST_OPAQUE = 3;

// Traverses one hierarchy over instances. Gives whether it hit something nearer than `t_max`,
// and moves that to the hit.
bool traverse(const int what, uint64_t scene_nodes, vec3 from, vec3 dir, float t_min, inout float t_max, uint mask, inout Hit h) {
	uint stack[STACK_SIZE], top = 0u, mesh_bottom = OUTSIDE, instance = 0u, current = 0u;
	uint64_t nodes = scene_nodes;
	vec3 origin = from, d = dir, slope = slopes(dir);
	bool found = false;
	// A direction that is no number would meet every box there is, and hold up the GPU.
	if (any(isnan(from + dir))) {
		return false;
	}
	while (true) {
		if (current < LEAF) {
			// A node: which of its four children does the ray meet, and where?
			NodeBuffer node = NodeBuffer(nodes + uint64_t(current * 64u));
			uvec4 w0 = node.at[0], w1 = node.at[1], w2 = node.at[2], children = node.at[3];
			vec3 corner = (uintBitsToFloat(w0.xyz) - origin) * slope, size = vec3(uintBitsToFloat(w0.w), uintBitsToFloat(w1.xy)) * slope;
			uvec3 low = uvec3(w1.zw, w2.x), high = w2.yzw;
			bvec3 back = lessThan(slope, vec3(0.0));
			uvec3 first = mix(low, high, back), last = mix(high, low, back);
			vec4 near = max(max(corner.x + size.x * bytes_of(first.x), corner.y + size.y * bytes_of(first.y)), max(corner.z + size.z * bytes_of(first.z), vec4(t_min)));
			vec4 far = min(min(corner.x + size.x * bytes_of(last.x), corner.y + size.y * bytes_of(last.y)), min(corner.z + size.z * bytes_of(last.z), vec4(t_max)));
			bvec4 met = lessThanEqual(near, far);
			// The nearest is next, and the others go on the stack.
			uint next = OUTSIDE;
			float next_near = 1e30;
			for (int i = 0; i < 4; i++) {
				if (met[i] && children[i] != 0u) {	// 0 is no child; the root is nobody's
					uint other = children[i];
					if (near[i] < next_near) {
						other = next;
						next = children[i];
						next_near = near[i];
					}
					if (other != OUTSIDE) {
						stack[top++] = other;
					}
				}
			}
			if (next != OUTSIDE) {
				current = next;
				continue;
			}
		} else if (mesh_bottom == OUTSIDE) {
			// An instance: on with its mesh, in the space of that.
			if (((current >> 24u) & mask) != 0u) {
				instance = current & 0xffffffu;
				RayInstance r = RayInstanceBuffer(F.tlas_instances).at[instance];
				if (r.nodes != 0ul) {
					origin = vec3(dot(r.row0, vec4(from, 1.0)), dot(r.row1, vec4(from, 1.0)), dot(r.row2, vec4(from, 1.0)));
					d = vec3(dot(r.row0.xyz, dir), dot(r.row1.xyz, dir), dot(r.row2.xyz, dir));
					slope = slopes(d);
					nodes = r.nodes;
					mesh_bottom = top;
					current = 0u;
					continue;
				}
			}
		} else {
			// Triangles.
			TriangleBuffer triangles = TriangleBuffer(nodes + uint64_t((current & 0x0fffffffu) * 48u));
			uint count = ((current >> 28u) & 7u) + 1u;
			for (uint i = 0u; i < count; i++) {
				vec4 v0 = triangles.at[i * 3u], e1 = triangles.at[i * 3u + 1u], e2 = triangles.at[i * 3u + 2u];
				vec3 p = cross(d, e2.xyz), s = origin - v0.xyz, q = cross(s, e1.xyz);
				float det = dot(e1.xyz, p), scale = 1.0 / det;
				float u = dot(s, p) * scale, v = dot(d, q) * scale, t = dot(e2.xyz, q) * scale;
				if (det == 0.0 || !(u >= -1e-6 && v >= -1e-6 && u + v <= 1.000001 && t >= t_min && t <= t_max)) {
					continue;
				}
				if (what == ANY) {
					return true;
				}
				uint geometry = floatBitsToUint(e1.w);
				Hit candidate = Hit(instance, geometry & ~LEAF, floatBitsToUint(v0.w), vec2(u, v), t);
#ifdef TRANSPARENT_HIT
				if (what == TRANSPARENT) {
					TRANSPARENT_HIT(candidate, dir, det < 0.0);
					continue;
				}
#endif
				if (what != CLOSEST_OPAQUE && geometry >= LEAF && is_cutout_hit(candidate, dir)) {
					continue;
				}
				h = candidate;
				t_max = t;
				found = true;
			}
		}
		if (top == mesh_bottom) {
			// Done with the mesh: back to the world.
			nodes = scene_nodes;
			origin = from;
			d = dir;
			slope = slopes(dir);
			mesh_bottom = OUTSIDE;
		}
		if (top == 0u) {
			break;
		}
		current = stack[--top];
	}
	return found;
}

bool trace_closest(vec3 from, vec3 dir, float t_min, float t_max, uint mask, out Hit h) {
	bool found = false;
	int trees = (mask & MASK_NO_SHADOW) != 0u ? 2 : 1;
	for (int i = 0; i < trees; i++) {
		found = traverse(CLOSEST, i == 0 ? F.solid_nodes : F.shadowless_nodes, from, dir, t_min, t_max, mask, h) || found;
	}
	return found;
}
float trace_distance(vec3 from, vec3 dir, float t_min, float t_max, uint mask) {
	Hit h;
	traverse(CLOSEST_OPAQUE, F.solid_nodes, from, dir, t_min, t_max, mask, h);
	return t_max;
}
bool is_occluded(vec3 from, vec3 dir, float t_max, uint mask) {
	Hit h;
	return traverse(ANY, F.solid_nodes, from, dir, 0.0, t_max, mask, h);
}
#ifdef TRANSPARENT_HIT
void trace_transparent(vec3 from, vec3 dir, float t_min) {
	Hit h;
	float t_max = RAY_MAX;
	traverse(TRANSPARENT, F.transparent_nodes, from, dir, t_min, t_max, MASK_TRANSPARENT, h);
}
#endif
