// Shadow maps: the shadows of a player who chose them over rays from every pixel. lighting.glsl
// includes this when SHADOW_MAPS is defined.
//
// A point light has an octahedral map of the distance to what it shines on, in every direction.
// shadow_map.comp traces those, a few parts in a frame. The sun has three maps around the
// camera, each four times as wide as the one before, which are drawn with triangles.
//
// A map is only right in the middle of a texel. So a lookup compares each texel with the
// distance that the plane of the surface has there, when that is nearer than the pixel itself:
// then a surface does not shade itself, however wide the texels are.

// --- point lights ------------------------------------------------------------

const int LIGHT_MAP_SIZE = 128, LIGHT_MAPS_ACROSS = 8;		// 32 maps: also in shadow_maps.slarp
ivec2 light_map_corner(int slot) { return ivec2(slot % LIGHT_MAPS_ACROSS, slot / LIGHT_MAPS_ACROSS) * LIGHT_MAP_SIZE; }
vec3 light_map_dir(ivec2 texel) { return octa_decode((vec2(texel) + 0.5) / float(LIGHT_MAP_SIZE) * 2.0 - 1.0); }
// Beyond an edge an octahedral map goes on at the same edge, the other way round.
ivec2 light_map_wrap(ivec2 t) {
	if (t.x < 0 || t.x >= LIGHT_MAP_SIZE) {
		t = ivec2(t.x < 0 ? -1 - t.x : 2 * LIGHT_MAP_SIZE - 1 - t.x, LIGHT_MAP_SIZE - 1 - t.y);
	}
	if (t.y < 0 || t.y >= LIGHT_MAP_SIZE) {
		t = ivec2(LIGHT_MAP_SIZE - 1 - t.x, t.y < 0 ? -1 - t.y : 2 * LIGHT_MAP_SIZE - 1 - t.y);
	}
	return t;
}
// The number of the map of a light, or -1: shadow_maps.slarp hands them out.
int light_map_of(PointLight l) { return int(l.casts_shadow + 0.5) - 2; }

vec2 disc_tap(int i, float count, vec2 u) { float a = TAU * u.y + 2.39996 * float(i); return sqrt((float(i) + u.x) / count) * vec2(cos(a), sin(a)); }
// What a light shines on beside a direction, at `offset` across it: the distance, or 0 when that
// is not before the surface.
float light_map_blocker(ivec2 corner, vec3 dir, mat3 across, vec2 offset, float dist, float plane, vec3 normal) {
	ivec2 texel = light_map_wrap(ivec2(floor((octa_encode(dir + across[0] * offset.x + across[1] * offset.y) * 0.5 + 0.5) * float(LIGHT_MAP_SIZE))));
	float slope = dot(light_map_dir(texel), normal), stored = texelFetch(textures[F.light_maps], corner + texel, 0).x;
	float here = slope * plane > 0.0 ? min(plane / slope, dist) : dist;
	return stored < here - 0.03 - 0.004 * dist ? stored : 0.0;
}
// The share of a point light that arrives at a surface. The frame of a lantern is so near to its
// flame that its shadows have edges of a metre, so this looks first how far off what throws the
// shadow is.
float light_map_arrives(PointLight l, vec3 position, vec3 normal, vec2 u) {
	const float TEXEL = 2.5 / float(LIGHT_MAP_SIZE);		// about the angle of a texel
	int slot = light_map_of(l);
	if (slot < 0) {
		return 1.0;
	}
	ivec2 corner = light_map_corner(slot);
	vec3 from_light = position - l.position;
	float dist = length(from_light), plane = dot(from_light, normal);
	vec3 dir = from_light / dist;
	mat3 across = tangent_basis(dir);
	float inverse = 0.0, blockers = 0.0;
	for (int i = 0; i < 5; i++) {
		float blocker = light_map_blocker(corner, dir, across, disc_tap(i, 5.0, u) * (TEXEL + l.radius * 2.5), dist, plane, normal);
		if (blocker > 0.0) {
			inverse += 1.0 / blocker;
			blockers += 1.0;
		}
	}
	if (blockers == 0.0) {
		return 1.0;
	}
	float width = max(l.radius * (inverse / blockers - 1.0 / dist), TEXEL * 0.7), arrives = 0.0;
	for (int i = 0; i < 6; i++) {
		arrives += light_map_blocker(corner, dir, across, disc_tap(i, 6.0, u.yx) * min(width, 0.5), dist, plane, normal) > 0.0 ? 0.0 : 1.0 / 6.0;
	}
	return arrives;
}
// The same for a position in the air, from one texel.
bool light_map_arrives(PointLight l, vec3 position, vec2 u) {
	int slot = light_map_of(l);
	if (slot < 0) {
		return true;
	}
	vec3 from_light = position - l.position;
	ivec2 texel = light_map_wrap(ivec2(floor((octa_encode(from_light) * 0.5 + 0.5) * float(LIGHT_MAP_SIZE) + u - 0.5)));
	return texelFetch(textures[F.light_maps], light_map_corner(slot) + texel, 0).x > length(from_light) - 0.05;
}

// --- the sun -----------------------------------------------------------------

const int SUN_MAPS = 3;
const float SUN_MAP_DEPTH = 500.0;		// metres from the front of a map to its back: also in lantaarn.slarp
// A map of the sun: the middle, across the light and along it, and half its width in metres.
vec4 sun_map_place(int i) { return i == 0 ? F.sun_place0 : i == 1 ? F.sun_place1 : F.sun_place2; }
uint sun_map_texture(int i) { return i == 0 ? F.sun_map0 : i == 1 ? F.sun_map1 : F.sun_map2; }
vec3 to_sun_space(vec3 v) { return vec3(dot(v, F.sun_right), dot(v, F.sun_up), dot(v, F.sun_dir)); }
// The narrowest map that a position lies in, or -1.
int sun_map_at(vec3 p, float margin) {
	for (int i = 0; i < SUN_MAPS; i++) {
		vec4 place = sun_map_place(i);
		if (max(abs(p.x - place.x), abs(p.y - place.y)) < place.w - margin) {
			return i;
		}
	}
	return -1;
}
// How far what the sun shines on lies above a position in sun space, towards the sun, at a
// texel near it. Below zero nothing is in the way. `slope` is what the surface rises across the
// light, in metres for a metre.
float sun_map_above(int i, vec3 p, vec2 offset, vec2 slope) {
	vec4 place = sun_map_place(i);
	float size = float(textureSize(textures[sun_map_texture(i)], 0).x), metres = 2.0 * place.w / size;
	ivec2 texel = ivec2(floor((p.xy + offset - place.xy) / metres + size * 0.5));
	vec2 middle = (vec2(texel) + 0.5 - size * 0.5) * metres + place.xy;
	float stored = (texelFetch(textures[sun_map_texture(i)], texel, 0).x - 0.5) * SUN_MAP_DEPTH + place.z;
	return stored - p.z - max(dot(middle - p.xy, slope), 0.0);
}

// The share of the sun that arrives at a surface.
float sun_map_arrives(vec3 position, vec3 normal, vec2 u) {
	vec3 p = to_sun_space(position), n = to_sun_space(normal);
	int i = sun_map_at(p, 1.0);
	if (i < 0) {
		return 1.0;
	}
	vec2 slope = -n.xy / max(n.z, 0.05);
	float metres = 2.0 * sun_map_place(i).w / float(textureSize(textures[sun_map_texture(i)], 0).x), spread = sun_cone(), margin = 0.02 + 0.25 * metres;
	// First how far off what throws the shadow is: the further, the softer its edge.
	float above = 0.0, blockers = 0.0;
	for (int k = 0; k < 4; k++) {
		float gap = sun_map_above(i, p, disc_tap(k, 4.0, u) * (metres + spread * 6.0), slope);
		if (gap > margin) {
			above += gap;
			blockers += 1.0;
		}
	}
	if (blockers == 0.0) {
		return 1.0;
	}
	float width = max(spread * above / blockers, metres * 0.8), arrives = 0.0;
	if (blockers == 4.0 && width < metres + spread * 6.0) {
		return 0.0;		// in the middle of a shadow
	}
	for (int k = 0; k < 6; k++) {
		arrives += sun_map_above(i, p, disc_tap(k, 6.0, u.yx) * width, slope) > margin ? 0.0 : 1.0 / 6.0;
	}
	return arrives;
}
// How many metres of leaves the sun goes through before it is here. A map does not know what is
// in the way, so what is thicker than a crown is taken for a wall.
float sun_map_foliage(vec3 position, float depth, vec2 u) {
	vec3 p = to_sun_space(position);
	int i = sun_map_at(p, 1.0);
	float light = 0.0;
	for (int k = 0; i >= 0 && k < 3; k++) {
		float gap = max(sun_map_above(i, p, disc_tap(k, 3.0, u) * 0.15, vec2(0.0)), 0.0);
		light += gap > depth * 3.0 ? 0.0 : exp(-gap / depth) / 3.0;
	}
	return i < 0 ? 1.0 : light;
}
// The same as `sun_map_arrives` for a position in the air, from one texel.
bool sun_map_arrives(vec3 position, vec2 u) {
	vec3 p = to_sun_space(position);
	int i = sun_map_at(p, 1.0);
	return i < 0 || sun_map_above(i, p, (u - 0.5) * 0.2, vec2(0.0)) < 0.05;
}
