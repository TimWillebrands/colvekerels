#version 460
// The same for a geometry with holes in it.
#include "hits.glsl"
layout(location = 0) flat in uint instance_index;
layout(location = 0) out uvec2 triangle;

void main() {
	vec3 dir = normalize(view_ray((gl_FragCoord.xy + F.jitter) / vec2(F.render_size)));
	if (is_cutout_hit(hit_on(instance_index, uint(pc.a), uint(gl_PrimitiveID), dir), dir)) {
		discard;
	}
	triangle = uvec2(instance_index, uint(pc.a) << 24u | uint(gl_PrimitiveID));
}
