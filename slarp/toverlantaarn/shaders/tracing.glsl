// Ray tracing against the scene. With SOFTWARE_RAYS defined it does without hardware: see
// software_rays.glsl.
#ifndef SOFTWARE_RAYS
#extension GL_EXT_ray_query : require
#endif
#include "hits.glsl"

#ifdef TRANSPARENT_HIT
// What transparent.comp does with a hit of `trace_transparent`.
void TRANSPARENT_HIT(Hit h, vec3 dir, bool front_face);
#endif

#ifdef SOFTWARE_RAYS
#include "software_rays.glsl"
#else
layout(set = 0, binding = 3) uniform accelerationStructureEXT tlas;

#define CANDIDATE(q) Hit(rayQueryGetIntersectionInstanceCustomIndexEXT(q, false), rayQueryGetIntersectionGeometryIndexEXT(q, false), \
		rayQueryGetIntersectionPrimitiveIndexEXT(q, false), rayQueryGetIntersectionBarycentricsEXT(q, false), rayQueryGetIntersectionTEXT(q, false))
// The closest hit, with alpha testing.
bool trace_closest(vec3 from, vec3 dir, float t_min, float t_max, uint mask, out Hit h) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, tlas, 0u, mask, from, t_min, dir, t_max);
	while (rayQueryProceedEXT(q)) {
		if (!is_cutout_hit(CANDIDATE(q), dir)) {
			rayQueryConfirmIntersectionEXT(q);
		}
	}
	if (rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionNoneEXT) {
		return false;
	}
	h = Hit(rayQueryGetIntersectionInstanceCustomIndexEXT(q, true), rayQueryGetIntersectionGeometryIndexEXT(q, true),
			rayQueryGetIntersectionPrimitiveIndexEXT(q, true), rayQueryGetIntersectionBarycentricsEXT(q, true), rayQueryGetIntersectionTEXT(q, true));
	return true;
}
// The distance to the closest hit, or `t_max`. Alpha-tested geometry counts as opaque, as it does
// for a shadow ray.
float trace_distance(vec3 from, vec3 dir, float t_min, float t_max, uint mask) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, tlas, gl_RayFlagsOpaqueEXT, mask, from, t_min, dir, t_max);
	rayQueryProceedEXT(q);
	return rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionNoneEXT ? t_max : rayQueryGetIntersectionTEXT(q, true);
}
// Whether anything is in the way, for shadow rays. Alpha-tested geometry counts as opaque.
bool is_occluded(vec3 from, vec3 dir, float t_max, uint mask) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, tlas, gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsOpaqueEXT, mask, from, 0.0, dir, t_max);
	rayQueryProceedEXT(q);
	return rayQueryGetIntersectionTypeEXT(q, true) != gl_RayQueryCommittedIntersectionNoneEXT;
}
#ifdef TRANSPARENT_HIT
// Calls TRANSPARENT_HIT for everything transparent along a ray, in no order.
void trace_transparent(vec3 from, vec3 dir, float t_min) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, tlas, gl_RayFlagsNoOpaqueEXT, MASK_TRANSPARENT, from, t_min, dir, RAY_MAX);
	while (rayQueryProceedEXT(q)) {
		TRANSPARENT_HIT(CANDIDATE(q), dir, rayQueryGetIntersectionFrontFaceEXT(q, false));
	}
}
#endif
#endif
// Offsets a ray origin from the surface, so that the ray does not hit what it leaves.
vec3 offset_origin(vec3 position, vec3 geometric_normal) { return position + geometric_normal * (0.002 + 0.0004 * distance(position, F.camera_pos)); }
