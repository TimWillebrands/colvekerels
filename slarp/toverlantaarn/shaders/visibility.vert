#version 460
// Primary visibility by rasterising: which triangle every pixel shows. A draw is a geometry
// for all instances of a group. pc.a is its number in the mesh and pc.b that in the scene.
#include "hits.glsl"
layout(location = 0) flat out uint instance_index;

void main() {
	instance_index = uint(gl_InstanceIndex);
	gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
	if (((VulkanInstanceBuffer(F.tlas_instances_in).at[gl_InstanceIndex].index_and_mask >> 24u) & MASK_ALL) == 0u) {
		return;
	}
	vec3 position = PositionBuffer(GeometryBuffer(F.geometries).at[pc.b].positions).at[gl_VertexIndex];
	vec4 p = F.view_proj * vec4(InstanceBuffer(F.instances).at[gl_InstanceIndex].transform * vec4(position, 1.0), 1.0);
	// The middle of a pixel is where its jittered view ray goes. The depth runs from 1, near the
	// camera, to 0 far away, which spreads the precision of a float evenly.
	gl_Position = vec4(vec2(p.x, -p.y) - 2.0 * F.jitter / vec2(F.render_size) * p.w, 0.02, p.w);
}
