// The surface that every pixel shows, for the G-buffer that the lighting passes read.

void main() {
	ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
	if (!in_bounds(pixel)) {
		return;
	}
	vec2 uv = (vec2(pixel) + 0.5 + F.jitter) / vec2(F.render_size);
	vec3 camera_ray = view_ray(uv);
	float ray_length = length(camera_ray);
	vec3 dir = camera_ray / ray_length;
	Hit h;
#ifdef FROM_VISIBILITY
	uvec2 seen = texelFetch(textures_u[F.visibility], pixel, 0).xy;
	bool found = seen.x != 0xffffffffu;
	if (found) {
		h = hit_on(seen.x, seen.y >> 24u, seen.y & 0xffffffu, dir);
	}
#else
	bool found = trace_closest(F.camera_pos, dir, 0.02, RAY_MAX, MASK_ALL, h);
#endif
	if (!found) {
		STORE(depth, pixel, vec4(0.0));
		STORE(albedo, pixel, vec4(0.0));
		STORE(material_params, pixel, vec4(1.0, 0.0, 0.0, 0.0));
		STORE(normals, pixel, vec4(0.0));
		STORE(emission, pixel, vec4(0.0));
		STORE(motion_vectors, pixel, vec4(world_to_prev_uv(F.camera_pos + dir * 100000.0) - world_to_uv(F.camera_pos + dir * 100000.0), 0.0, 0.0));
		return;
	}
	HitSurface s = load_hit(h, dir, h.t * F.pixel_angle);
	MaterialSample material = evaluate_material(s);
	Instance instance = InstanceBuffer(F.instances).at[h.instance];
	// A normal that the normal map turned away from the camera would be lit from behind.
	float n_dot_v = dot(material.normal, dir);
	if (n_dot_v > 0.0 && material.kind != SURFACE_WATER) {
		material.normal = normalize(material.normal - dir * (n_dot_v + 0.02));
	}
	STORE(depth, pixel, vec4(h.t / ray_length));
	STORE(albedo, pixel, vec4(sqrt(clamp(material.albedo, 0.0, 1.0)), 1.0));
	STORE(material_params, pixel, vec4(material.roughness, material.specular, material.translucency, float(material.kind) / 255.0));
	STORE(normals, pixel, vec4(octa_encode(material.normal), octa_encode(s.geometric_normal)));
	STORE(emission, pixel, vec4(material.emission, float(s.material)));
	STORE(motion_vectors, pixel, vec4(world_to_prev_uv(instance.prev_transform * vec4(s.object_position, 1.0)) - world_to_uv(s.position), 0.0, 0.0));
}
