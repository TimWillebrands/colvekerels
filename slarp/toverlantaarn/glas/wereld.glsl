// Rays through the world, and what they meet.
#extension GL_EXT_ray_query : require
#extension GL_EXT_ray_tracing_position_fetch : disable
#include "verf.glsl"

layout(set = 0, binding = 3) uniform accelerationStructureEXT world;

// Which things a ray sees.
const uint SOLID = 1u;		// they throw shadows
const uint SHOWN = 2u;		// only the eye and a mirror see them
const uint WATERS = 4u;
const uint HOUSING = 8u;	// what holds a flame: no shadow in its own light
const uint ALL = 15u;
const uint VEILS = 16u;		// what lets light through: only sluier.comp looks for it

struct Hit {
	uint thing;
	uint part;
	uint triangle;
	vec2 at;		// in the triangle
	float far;
};

layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Places { vec3 at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Indices { uvec3 at[]; };

// `wide` is what a pixel takes there, across the ray, in metres.
Spot spot_of(Hit h, vec3 dir, float wide) {
	Thing thing = Things(F.things).at[h.thing];
	Part part = Parts(F.parts).at[thing.first_part + h.part];
	uvec3 k = Indices(part.indices).at[h.triangle];
	Corner a = Corners(part.corners).at[k.x], b = Corners(part.corners).at[k.y], c = Corners(part.corners).at[k.z];
	vec3 pa = Places(part.places).at[k.x], pb = Places(part.places).at[k.y], pc = Places(part.places).at[k.z];
	vec3 w = vec3(1.0 - h.at.x - h.at.y, h.at);
	Spot s;
	mat3 turn = mat3(thing.now);
	vec3 e1 = turn * (pb - pa), e2 = turn * (pc - pa);
	s.at_home = pa * w.x + pb * w.y + pc * w.z;
	s.place = thing.now * vec4(s.at_home, 1.0);
	s.origin = thing.now[3];
	vec3 n = cross(e1, e2);
	float area = length(n);
	n = area > 0.0 ? n / area : -dir;
	s.flat_normal = dot(n, dir) > 0.0 ? -n : n;
	// Normals turn along with a thing that is stretched, too.
	mat3 turn_normal = mat3(cross(turn[1], turn[2]), cross(turn[2], turn[0]), cross(turn[0], turn[1]));
	vec3 corners = turn_normal * (from_octa(a.normal) * w.x + from_octa(b.normal) * w.y + from_octa(c.normal) * w.z);
	corners = dot(corners, corners) > 0.0 ? normalize(corners) : s.flat_normal;
	s.normal = dot(corners, s.flat_normal) < 0.0 ? -corners : corners;
	s.uv = a.uv * w.x + b.uv * w.y + c.uv * w.z;
	s.extra = vec2(a.extra.x * w.x + b.extra.x * w.y + c.extra.x * w.z, a.extra.y);
	s.rect = vec4(unpackUnorm2x16(a.rect_low), unpackUnorm2x16(a.rect_high));
	s.tint = (unpackUnorm4x8(a.tint) * w.x + unpackUnorm4x8(b.tint) * w.y + unpackUnorm4x8(c.tint) * w.z) * thing.tint;
	// How fast u and v grow along the face.
	vec3 q1 = cross(e2, n), q2 = cross(n, e1);
	vec2 d1 = b.uv - a.uv, d2 = c.uv - a.uv;
	s.across = area > 0.0 ? (q1 * d1.x + q2 * d2.x) / area : vec3(0.0);
	s.along = area > 0.0 ? (q1 * d1.y + q2 * d2.y) / area : vec3(0.0);
	s.metres = wide / sqrt(max(abs(dot(n, dir)), 0.05));
	s.variation = thing.variation;
	s.seed = thing.seed;
	s.paint = part.paint;
	return s;
}

// Whether a ray goes through a hole in the paint here. Among reeds and leaves it asks this
// many times over, so only cobbles, which make their own holes, get the whole spot.
bool through_hole(Hit h, vec3 dir) {
	Thing thing = Things(F.things).at[h.thing];
	Part part = Parts(F.parts).at[thing.first_part + h.part];
	Spot s;
	if (Verf_at(paint_at(part.paint)).head.kind == KEIEN) {
		bool hole;
		s = spot_of(h, dir, h.far * F.pixel);
		keien(s, Keien_at(paint_at(part.paint)).it, hole);
		return hole;
	}
	uvec3 k = Indices(part.indices).at[h.triangle];
	Corners corners = Corners(part.corners);
	vec3 w = vec3(1.0 - h.at.x - h.at.y, h.at);
	s.uv = corners.at[k.x].uv * w.x + corners.at[k.y].uv * w.y + corners.at[k.z].uv * w.z;
	s.rect = vec4(unpackUnorm2x16(corners.at[k.x].rect_low), unpackUnorm2x16(corners.at[k.x].rect_high));
	s.tint = vec4(dot(w, vec3(unpackUnorm4x8(corners.at[k.x].tint).a, unpackUnorm4x8(corners.at[k.y].tint).a, unpackUnorm4x8(corners.at[k.z].tint).a)) * thing.tint.a);
	s.paint = part.paint;
	return open_at(s);
}

// The nearest thing along a ray, holes in paint left out.
bool meets(vec3 from, vec3 dir, float near, float far, uint mask, out Hit h) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, world, 0u, mask, from, near, dir, far);
	while (rayQueryProceedEXT(q)) {
		Hit c = Hit(rayQueryGetIntersectionInstanceCustomIndexEXT(q, false), rayQueryGetIntersectionGeometryIndexEXT(q, false),
				rayQueryGetIntersectionPrimitiveIndexEXT(q, false), rayQueryGetIntersectionBarycentricsEXT(q, false), rayQueryGetIntersectionTEXT(q, false));
		if (!through_hole(c, dir)) {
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
// Whether anything stands between. Paint with holes blocks as if it had none.
bool blocked(vec3 from, vec3 dir, float far) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, world, gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsOpaqueEXT, SOLID, from, 0.0, dir, far);
	rayQueryProceedEXT(q);
	return rayQueryGetIntersectionTypeEXT(q, true) != gl_RayQueryCommittedIntersectionNoneEXT;
}
// A place just off the surface, so that a ray does not meet what it leaves.
vec3 off(vec3 place, vec3 flat_normal) { return place + flat_normal * (0.002 + 0.0004 * distance(place, F.eye)); }
