#version 460
// Draws a shadow map of the sun: the depth of everything solid, as the sun sees it. pc.a is
// the number of the geometry in its mesh, pc.b that in the scene and pc.c the map. See
// shadow_maps.glsl.
#include "hits.glsl"
const float SUN_MAP_DEPTH = 500.0;

void main() {
	gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
	if (((VulkanInstanceBuffer(F.tlas_instances_in).at[gl_InstanceIndex].index_and_mask >> 24u) & (MASK_SOLID | MASK_HOUSING)) == 0u) {
		return;
	}
	vec3 at = InstanceBuffer(F.instances).at[gl_InstanceIndex].transform * vec4(PositionBuffer(GeometryBuffer(F.geometries).at[pc.b].positions).at[gl_VertexIndex], 1.0);
	vec4 place = pc.c == 0 ? F.sun_place0 : pc.c == 1 ? F.sun_place1 : F.sun_place2;
	gl_Position = vec4((vec2(dot(at, F.sun_right), dot(at, F.sun_up)) - place.xy) / place.w, (dot(at, F.sun_dir) - place.z) / SUN_MAP_DEPTH + 0.5, 1.0);
}
