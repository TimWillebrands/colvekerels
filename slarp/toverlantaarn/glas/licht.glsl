// Light: the sun or the moon, the lamps, the sky, and the cache of light that holds
// how bright every surface around the camera is.
//
// Light is counted as Godot counts it, so the lamps of a level keep their numbers: a
// surface sends out its albedo times what falls on it, where a lamp gives its colour,
// times its falloff, times the cosine.
#include "wereld.glsl"

// What the sun gives here, under the clouds. Whether something stands between is for
// `sun_reaches`.
vec3 sun_light(vec3 place) { return HOUR.sun_colour * HOUR.sun_energy * through_clouds(place); }
// The sine of the half angle of the disc that throws the shadows.
float sun_spread() { return sin(radians(max(HOUR.sun_softness, 0.1)) * 0.5); }
bool sun_reaches(vec3 from, vec2 u) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, world, gl_RayFlagsTerminateOnFirstHitEXT | gl_RayFlagsOpaqueEXT, SOLID | HOUSING, from, 0.0, in_cone(F.to_sun, sun_spread(), u), FAR);
	rayQueryProceedEXT(q);
	return rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionNoneEXT;
}

// --- lamps -------------------------------------------------------------------

// The world around the camera in cells, each with the lamps that reach into it.
const ivec3 CELLS = ivec3(48, 16, 48);
const float CELL = 4.0;
const uint CELL_LAMPS = 31u;
struct Cell { uint count; uint lamp[CELL_LAMPS]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Cells { Cell at[]; };

int cell_at(vec3 place) {
	ivec3 c = ivec3(floor((place - F.cell_corner) / CELL));
	return any(lessThan(c, ivec3(0))) || any(greaterThanEqual(c, CELLS)) ? -1 : c.x + CELLS.x * (c.z + CELLS.z * c.y);
}
// Godot's falloff of an OmniLight3D. Within the flame itself it grows no further.
float falloff(float far, Lamp l) {
	float n = far / l.reach;
	n *= n;
	n = max(1.0 - n * n, 0.0);
	return n * n * pow(max(far, l.radius), -l.decay);
}
// Does light from a place in the flame get here? What holds the flame is not in the way.
bool lamp_reaches(vec3 from, Lamp l, vec2 u) {
	if (l.throws < 0.5) {
		return true;
	}
	vec3 to = l.place - from;
	float far = length(to);
	vec3 d = in_cone(to / far, min(l.radius / far, 0.9), u);
	return !blocked(from, d, max(far - l.radius - 0.08, 0.0));
}

// One lamp of those that reach here, a bright one more often than a dim one, and how
// much more its light counts because the others were left out.
bool pick_lamp(vec3 place, vec3 normal, bool in_air, float u, out Lamp picked, out float weight) {
	int c = cell_at(place);
	weight = 0.0;
	if (c < 0) {
		return false;
	}
	Cells cells = Cells(F.cells);
	uint count = min(cells.at[c].count, CELL_LAMPS);
	float total = 0.0, chosen = 0.0;
	for (uint i = 0u; i < count; i++) {
		Lamp l = Lamps(F.lamps).at[cells.at[c].lamp[i]];
		vec3 to = l.place - place;
		float far = length(to);
		float share = bright(l.colour) * falloff(far, l) * (in_air ? l.mist : max(dot(normal, to / far), 0.0));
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

// What the sky sends down, as hemel.comp painted it, without its disc and stars.
vec3 sky_shine(vec3 dir) { return SAMPLE(sky_map, octa(dir) * 0.5 + 0.5).rgb; }
// The same for what it lights: the hour says how strong, and how much of it comes from
// everywhere at once.
vec3 sky_light(vec3 dir) { return mix(sky_shine(dir), HOUR.ambient_colour, HOUR.ambient_flat) * HOUR.ambient; }

// --- the cache of light ------------------------------------------------------

// Little patches of the world, larger further from the eye, each with the light that
// falls on it. A ray that hits something asks its patch instead of finding out all over
// again; patches that are asked for are kept up to date by kaats.comp, which asks the
// others in turn, so light goes round corners as often as it wants.
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Keys { uint at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Lights { vec4 at[]; };
struct Patch { vec3 place; uint normal; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Patches { Patch at[]; };
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Todo { uint x, y, z, count; };

float patch_size(vec3 place) { return 0.22 * exp2(floor(max(log2(max(distance(place, F.eye), 0.1) / 7.0), 0.0))); }

// The patch that a place lies in, or -1. When nobody asked for it before, `met` makes it: only
// for a place that a ray met, for beside it there may be a wall, or nothing at all.
int patch_at(vec3 place, vec3 normal, bool met) {
	float size = patch_size(place);
	vec3 a = abs(normal);
	uint face = a.x > a.y && a.x > a.z ? 0u : (a.y > a.z ? 1u : 2u);
	face = face * 2u + (normal[face] < 0.0 ? 1u : 0u);
	uvec3 c = uvec3(ivec3(floor((place + normal * size * 0.1) / size)));
	uint level = uint(round(log2(size / 0.22)));
	uint h = mixed(c.x + mixed(c.y + mixed(c.z + mixed(face + level * 8u))));
	uint key = mixed(c.z + mixed(face + mixed(c.x + mixed(c.y + level * 977u)))) | 1u;
	Keys keys = Keys(F.cache_keys);
	for (uint i = 0u; i < 8u; i++) {
		uint slot = (h + i) & (F.cache_size - 1u);
		uint there = keys.at[slot];
		if (there == 0u) {
			if (!met) {
				return -1;
			}
			there = atomicCompSwap(keys.at[slot], 0u, key);
			if (there == 0u) {
				Patches(F.cache_spots).at[slot] = Patch(place, packSnorm2x16(octa(normal)));
				Lights(F.cache_light).at[slot] = vec4(0.0);
				there = key;
			}
		}
		if (there == key) {
			Keys(F.cache_used).at[slot] = F.number;
			// Half of a patch may lie in the dark under a bank. So it moves now and then to where
			// it is asked for, and comes to know the light of all of it that is in view.
			if (met && dice() < 0.02) {
				Patches(F.cache_spots).at[slot] = Patch(place, packSnorm2x16(octa(normal)));
			}
			return int(slot);
		}
	}
	return -1;
}
// The light that falls on a surface. Between patches it takes one of them by chance.
vec3 patch_light(vec3 place, vec3 normal) {
	mat3 plane = around(normal);
	vec2 u = (dice2() - 0.5) * patch_size(place);
	int slot = patch_at(place + plane[0] * u.x + plane[1] * u.y, normal, false);
	if (slot < 0) {
		slot = patch_at(place, normal, true);
	}
	return slot < 0 ? vec3(0.0) : Lights(F.cache_light).at[slot].rgb;
}

// How much of the light that windows and lanterns give off goes round with the rays:
// most have a lamp beside them that does the lighting.
const float GLOW_SHARE = 0.4;

// What the thing that a ray met sends back along it.
vec3 light_of(Hit h, vec3 dir, float wide) {
	Spot s = spot_of(h, dir, h.far * wide + 0.01);
	Look o = look_of(s);
	return o.albedo * patch_light(s.place, s.flat_normal) + min(o.glow * GLOW_SHARE, vec3(4.0));
}
// What comes back along a ray. `far` is where it met something. `wide` is how much of
// the world the ray stands for, as an angle. Mist (`in_air`) takes the sky as the eye
// sees it: an hour may make it stronger for what stands on the ground.
vec3 light_along(vec3 from, vec3 dir, float wide, bool in_air, out float far) {
	Hit h;
	if (!meets(from, dir, 0.0, FAR, SOLID | HOUSING, h)) {
		far = FAR;
		return in_air ? sky_shine(dir) / max(Skys(F.sky).at[0].light_strength, 0.01) : sky_light(dir);
	}
	far = h.far;
	return light_of(h, dir, wide);
}
