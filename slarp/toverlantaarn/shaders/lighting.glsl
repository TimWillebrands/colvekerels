// Lighting: the sun or the moon, the point lights, the sky, and the irradiance cache for
// the surfaces around the camera.
//
// Light has the units of Godot, so the lights of a level keep their values: a surface
// reflects its albedo times the light on it, where a point light gives its colour, times
// its attenuation, times the cosine.
#include "tracing.glsl"

// The light of the sun, with cloud shadows. Occlusion is for `sun_visible`.
vec3 sun_light(vec3 position) { return HOUR.sun_colour * HOUR.sun_energy * cloud_shadow(position); }
// The sine of the angular radius of the sun, which makes its shadows soft.
float sun_cone() { return sin(radians(max(HOUR.sun_softness, 0.1)) * 0.5); }
// A shadow ray. A shader that needs more than one traces them in a loop: every place that
// traces has the whole of `is_occluded` in it, which is a lot of code without hardware for it.
struct ShadowRay { vec3 from, dir; float reach; uint mask; };
bool arrives(ShadowRay r) { return r.reach <= 0.0 || !is_occluded(r.from, r.dir, r.reach, r.mask); }
ShadowRay ray_to_sun(vec3 from, vec2 u) { return ShadowRay(from, sample_cone(F.sun_dir, sun_cone(), u), RAY_MAX, MASK_SOLID | MASK_HOUSING); }

// --- point lights ------------------------------------------------------------

// The light grid: world-space cells around the camera, each with the lights that reach into
// it.
const ivec3 LIGHT_GRID_SIZE = ivec3(48, 16, 48);
const float LIGHT_CELL_SIZE = 4.0;
const uint MAX_CELL_LIGHTS = 31u;
struct LightCell { uint count; uint lights[MAX_CELL_LIGHTS]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer LightCellBuffer { LightCell at[]; };

int light_cell_index(vec3 position) {
	ivec3 c = ivec3(floor((position - F.light_grid_origin) / LIGHT_CELL_SIZE));
	return any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, LIGHT_GRID_SIZE)) ? -1 : c.x + LIGHT_GRID_SIZE.x * (c.z + LIGHT_GRID_SIZE.z * c.y);
}
// The attenuation of an OmniLight3D in Godot, clamped at the radius of the light.
float attenuation(float dist, PointLight l) {
	float n = dist / l.range;
	n *= n;
	n = max(1.0 - n * n, 0.0);
	return n * n * pow(max(dist, l.radius), -l.attenuation);
}
// A shadow ray to a random point of the light. The housing of a flame does not occlude it.
ShadowRay ray_to_light(vec3 from, PointLight l, vec2 u) {
	vec3 to_light = l.position - from;
	float dist = length(to_light);
	return ShadowRay(from, sample_cone(to_light / dist, min(l.radius / dist, 0.9), u), l.casts_shadow < 0.5 ? 0.0 : dist - l.radius - 0.08, MASK_SOLID);
}

// Whether the sun or a light reaches a position in the air: with shadow maps for who chose
// those, and else with a ray.
#ifdef SHADOW_MAPS
#include "shadow_maps.glsl"
bool sun_visible(vec3 from, vec2 u) { return sun_map_arrives(from, u); }
bool light_visible(vec3 from, PointLight l, vec2 u) { return light_map_arrives(l, from, u); }
#else
bool sun_visible(vec3 from, vec2 u) { return arrives(ray_to_sun(from, u)); }
bool light_visible(vec3 from, PointLight l, vec2 u) { return arrives(ray_to_light(from, l, u)); }
#endif

// Samples one of the lights that reach here in proportion to its contribution. `weight` is
// one over the probability that it was picked.
bool sample_light(vec3 position, vec3 normal, bool in_fog, float u, out PointLight picked, out float weight) {
	int c = light_cell_index(position);
	weight = 0.0;
	if (c < 0) {
		return false;
	}
	LightCellBuffer cells = LightCellBuffer(F.light_grid);
	uint count = min(cells.at[c].count, MAX_CELL_LIGHTS);
	float total = 0.0, chosen = 0.0;
	for (uint i = 0u; i < count; i++) {
		PointLight l = PointLightBuffer(F.lights).at[cells.at[c].lights[i]];
		vec3 to_light = l.position - position;
		float dist = length(to_light);
		float share = luminance(l.colour) * attenuation(dist, l) * (in_fog ? l.fog : max(dot(normal, to_light / dist), 0.0));
		if (share <= 0.0) {
			continue;
		}
		total += share;
		float keep = share / total;
		if (u < keep) {
			picked = l;
			chosen = share;
			u /= keep;
		} else {
			u = (u - keep) / (1.0 - keep);
		}
	}
	weight = chosen > 0.0 ? total / chosen : 0.0;
	return chosen > 0.0;
}

// --- sky ---------------------------------------------------------------------

// The radiance of the sky as sky.comp rendered it, without its disc and stars.
vec3 sky_radiance(vec3 dir) { return SAMPLE(sky_map, octa_encode(dir) * 0.5 + 0.5).rgb; }
// The same as a light source: the hour sets its strength, and how much of it is a uniform
// ambient colour.
vec3 sky_ambient(vec3 dir) { return mix(sky_radiance(dir), HOUR.ambient_colour, HOUR.ambient_flat) * HOUR.ambient; }

// --- irradiance cache --------------------------------------------------------

// A hash grid of world-space cells, larger further from the camera, each with the
// irradiance of the surface in it. A ray hit reads its cell instead of tracing further
// rays. The cells that are read are kept up to date by cache_update.comp, whose rays read
// other cells in turn, so light bounces on without end.
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer UintBuffer { uint at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Vec4Buffer { vec4 at[]; };
struct CachePoint { vec3 position; uint normal; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer CachePointBuffer { CachePoint at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer CacheArgs { uint x, y, z, count; };

// How much larger than usual the cells are that this shader reads. With `cached_bounce` only
// what is in view has fine cells: a ray that ends somewhere in the world takes a coarse one, or
// all those rays together would keep every cell of the level in use.
float cache_coarseness = 1.0;
float cache_cell_size(vec3 position) { return cache_coarseness * 0.22 * exp2(floor(max(log2(max(distance(position, F.camera_pos), 0.1) / 7.0), 0.0))); }

// The slot of the cell that a position lies in, or -1. `insert` adds the cell when it is
// new: only for a position that a ray hit, because beside it there may be a wall, or
// nothing at all.
int cache_slot(vec3 position, vec3 normal, bool insert) {
	float size = cache_cell_size(position);
	vec3 a = abs(normal);
	uint face = a.x > a.y && a.x > a.z ? 0u : (a.y > a.z ? 1u : 2u);
	face = face * 2u + (normal[face] < 0.0 ? 1u : 0u);
	uvec3 c = uvec3(ivec3(floor((position + normal * size * 0.1) / size)));
	uint level = uint(round(log2(size / 0.22)));
	uint h = pcg_hash(c.x + pcg_hash(c.y + pcg_hash(c.z + pcg_hash(face + level * 8u))));
	uint key = pcg_hash(c.z + pcg_hash(face + pcg_hash(c.x + pcg_hash(c.y + level * 977u)))) | 1u;
	UintBuffer keys = UintBuffer(F.cache_keys);
	for (uint i = 0u; i < 8u; i++) {
		uint slot = (h + i) & (F.cache_size - 1u);
		uint stored = keys.at[slot];
		if (stored == 0u) {
			if (!insert) {
				return -1;
			}
			stored = atomicCompSwap(keys.at[slot], 0u, key);
			if (stored == 0u) {
				CachePointBuffer(F.cache_points).at[slot] = CachePoint(position, packSnorm2x16(octa_encode(normal)));
				Vec4Buffer(F.cache_irradiance).at[slot] = vec4(0.0);
				stored = key;
			}
		}
		if (stored == key) {
			UintBuffer(F.cache_last_used).at[slot] = F.frame_index;
			// Half of a cell may lie in the dark under a bank. So its sample point moves now and
			// then to a position where it is read, and the cell comes to average the light over all
			// of it that is in view.
			if (insert && rand() < 0.02) {
				CachePointBuffer(F.cache_points).at[slot] = CachePoint(position, packSnorm2x16(octa_encode(normal)));
			}
			return int(slot);
		}
	}
	return -1;
}
// The irradiance of a surface. The position is jittered by up to half a cell, which blends
// neighbouring cells.
vec3 cached_irradiance(vec3 position, vec3 normal) {
	mat3 plane = tangent_basis(normal);
	vec2 u = (rand2() - 0.5) * cache_cell_size(position);
	int slot = cache_slot(position + plane[0] * u.x + plane[1] * u.y, normal, false);
	if (slot < 0) {
		slot = cache_slot(position, normal, true);
	}
	return slot < 0 ? vec3(0.0) : Vec4Buffer(F.cache_irradiance).at[slot].rgb;
}

// For who chose it (cached_bounce.comp), the cells also hold the indirect light apart from the
// rest, with the direction that it mostly comes from, as 16-bit floats.
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer BounceBuffer { uvec4 at[]; };
struct Bounce { vec3 light; vec3 from; };
Bounce load_bounce(int slot) {
	uvec4 n = BounceBuffer(F.cache_bounce).at[slot];
	return Bounce(vec3(unpackHalf2x16(n.x), unpackHalf2x16(n.y).x), vec3(unpackHalf2x16(n.z), unpackHalf2x16(n.w).x));
}
void store_bounce(uint slot, Bounce b) {
	BounceBuffer(F.cache_bounce).at[slot] = uvec4(packHalf2x16(b.light.rg), packHalf2x16(vec2(b.light.b, 0.0)), packHalf2x16(b.from.xy), packHalf2x16(vec2(b.from.z, 0.0)));
}

// The share of the emission of windows and lanterns that counts as indirect light: most
// have a light beside them that does the lighting.
const float EMISSION_SCALE = 0.4;

// The radiance that a hit sends back along the ray.
vec3 hit_radiance(Hit h, vec3 dir, float cone_angle) {
	HitSurface s = load_hit(h, dir, h.t * cone_angle + 0.01);
	LightSource o = evaluate_light(s);
	return o.albedo * cached_irradiance(s.position, s.geometric_normal) + min(o.emission * EMISSION_SCALE, vec3(4.0));
}
// The radiance along a ray. `dist` is the distance to the hit. `cone_angle` is the angle
// that the ray stands for, which sets the texture level at the hit. Fog (`in_fog`) takes
// the sky as the camera sees it: an hour may make it stronger as a light on the ground.
vec3 trace_radiance(vec3 from, vec3 dir, float cone_angle, bool in_fog, out float dist) {
	Hit h;
	if (!trace_closest(from, dir, 0.0, RAY_MAX, MASK_SOLID | MASK_HOUSING, h)) {
		dist = RAY_MAX;
		return in_fog ? sky_radiance(dir) / max(SkyBuffer(F.sky).at[0].light_strength, 0.01) : sky_ambient(dir);
	}
	dist = h.t;
	return hit_radiance(h, dir, cone_angle);
}
