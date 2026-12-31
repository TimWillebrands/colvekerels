// A hit: a place on a triangle of the scene, and loading the surface there. Rays find one, and
// so does visibility.frag.
#include "materials.glsl"

// Instance masks.
const uint MASK_SOLID = 1u;		// casts shadows
const uint MASK_NO_SHADOW = 2u;		// only for primary and reflection rays
const uint MASK_WATER = 4u;
const uint MASK_HOUSING = 8u;	// holds a flame: casts no shadow in its light
const uint MASK_ALL = 15u;
const uint MASK_TRANSPARENT = 16u;		// transparent: only transparent.comp traces these

struct Hit {
	uint instance;
	uint geometry;
	uint primitive;
	vec2 barycentrics;
	float t;
};

layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer PositionBuffer { vec3 at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer IndexBuffer { uvec3 at[]; };

// `footprint` is the size of a pixel there, across the ray, in metres.
HitSurface load_hit(Hit h, vec3 dir, float footprint) {
	Instance instance = InstanceBuffer(F.instances).at[h.instance];
	Geometry geometry = GeometryBuffer(F.geometries).at[instance.first_geometry + h.geometry];
	uvec3 k = IndexBuffer(geometry.indices).at[h.primitive];
	Vertex a = VertexBuffer(geometry.vertices).at[k.x], b = VertexBuffer(geometry.vertices).at[k.y], c = VertexBuffer(geometry.vertices).at[k.z];
	vec3 pa = PositionBuffer(geometry.positions).at[k.x], pb = PositionBuffer(geometry.positions).at[k.y], pc = PositionBuffer(geometry.positions).at[k.z];
	vec3 bary = vec3(1.0 - h.barycentrics.x - h.barycentrics.y, h.barycentrics);
	HitSurface s;
	mat3 rotation = mat3(instance.transform);
	vec3 e1 = rotation * (pb - pa), e2 = rotation * (pc - pa);
	s.object_position = pa * bary.x + pb * bary.y + pc * bary.z;
	s.position = instance.transform * vec4(s.object_position, 1.0);
	s.origin = instance.transform[3];
	vec3 n = cross(e1, e2);
	float area = length(n);
	n = area > 0.0 ? n / area : -dir;
	s.geometric_normal = dot(n, dir) > 0.0 ? -n : n;
	s.ray_dir = dir;
	// The cofactor matrix, which is right for normals under non-uniform scale too.
	mat3 normal_matrix = mat3(cross(rotation[1], rotation[2]), cross(rotation[2], rotation[0]), cross(rotation[0], rotation[1]));
	vec3 interpolated = normal_matrix * (octa_decode(a.normal) * bary.x + octa_decode(b.normal) * bary.y + octa_decode(c.normal) * bary.z);
	interpolated = dot(interpolated, interpolated) > 0.0 ? normalize(interpolated) : s.geometric_normal;
	s.normal = dot(interpolated, s.geometric_normal) < 0.0 ? -interpolated : interpolated;
	s.uv = a.uv * bary.x + b.uv * bary.y + c.uv * bary.z;
	s.extra = vec2(a.extra.x * bary.x + b.extra.x * bary.y + c.extra.x * bary.z, a.extra.y);
	s.atlas_rect = vec4(unpackUnorm2x16(a.rect_min), unpackUnorm2x16(a.rect_max));
	s.tint = (unpackUnorm4x8(a.tint) * bary.x + unpackUnorm4x8(b.tint) * bary.y + unpackUnorm4x8(c.tint) * bary.z) * instance.tint;
	// The gradients of u and v over the triangle.
	vec3 q1 = cross(e2, n), q2 = cross(n, e1);
	vec2 d1 = b.uv - a.uv, d2 = c.uv - a.uv;
	s.grad_u = area > 0.0 ? (q1 * d1.x + q2 * d2.x) / area : vec3(0.0);
	s.grad_v = area > 0.0 ? (q1 * d1.y + q2 * d2.y) / area : vec3(0.0);
	s.footprint = footprint / sqrt(max(abs(dot(n, dir)), 0.05));
	s.variation = instance.variation;
	s.seed = instance.seed;
	s.material = geometry.material;
	return s;
}

// The alpha test of a candidate hit; true where it is cut out. Among reeds and leaves it
// runs many times per ray, so only cobbles, whose cutouts are procedural, load the whole
// surface.
bool is_cutout_hit(Hit h, vec3 dir) {
	Instance instance = InstanceBuffer(F.instances).at[h.instance];
	Geometry geometry = GeometryBuffer(F.geometries).at[instance.first_geometry + h.geometry];
	HitSurface s;
	if (ModelMaterialRef(material_address(geometry.material)).header.kind == KEIEN) {
		s = load_hit(h, dir, h.t * F.pixel_angle);
		KeienMaterial m = KeienMaterialRef(material_address(geometry.material)).params;
		float footprint = s.footprint * max(length(s.grad_u), length(s.grad_v));
		return cobble_at(in_texels(s.uv, footprint), footprint / min(m.cobble.x, m.cobble.y), m).cutout;
	}
	uvec3 k = IndexBuffer(geometry.indices).at[h.primitive];
	VertexBuffer vertices = VertexBuffer(geometry.vertices);
	vec3 bary = vec3(1.0 - h.barycentrics.x - h.barycentrics.y, h.barycentrics);
	s.uv = vertices.at[k.x].uv * bary.x + vertices.at[k.y].uv * bary.y + vertices.at[k.z].uv * bary.z;
	s.atlas_rect = vec4(unpackUnorm2x16(vertices.at[k.x].rect_min), unpackUnorm2x16(vertices.at[k.x].rect_max));
	s.tint = vec4(dot(bary, vec3(unpackUnorm4x8(vertices.at[k.x].tint).a, unpackUnorm4x8(vertices.at[k.y].tint).a, unpackUnorm4x8(vertices.at[k.z].tint).a)) * instance.tint.a);
	s.material = geometry.material;
	return is_cutout(s);
}

// The hit on a triangle of which it is known that it is there, along a ray from the camera:
// visibility.frag found it. At its edges rounding may put the ray just beside it.
Hit hit_on(uint instance_index, uint geometry_index, uint primitive, vec3 dir) {
	Instance instance = InstanceBuffer(F.instances).at[instance_index];
	Geometry geometry = GeometryBuffer(F.geometries).at[instance.first_geometry + geometry_index];
	uvec3 k = IndexBuffer(geometry.indices).at[primitive];
	vec3 pa = PositionBuffer(geometry.positions).at[k.x];
	mat3 rotation = mat3(instance.transform);
	vec3 e1 = rotation * (PositionBuffer(geometry.positions).at[k.y] - pa), e2 = rotation * (PositionBuffer(geometry.positions).at[k.z] - pa);
	vec3 s = F.camera_pos - instance.transform * vec4(pa, 1.0), p = cross(dir, e2), q = cross(s, e1);
	float det = dot(e1, p), scale = det == 0.0 ? 0.0 : 1.0 / det;
	float u = clamp(dot(s, p) * scale, 0.0, 1.0), v = clamp(dot(dir, q) * scale, 0.0, 1.0 - u);
	return Hit(instance_index, geometry_index, primitive, vec2(u, v), dot(e1 * u + e2 * v - s, dir));
}
