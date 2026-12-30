// Probes: one in every tile of the screen, on the surface that is seen there, with a
// little map of 8 by 8 directions of what light comes in. This is the final gather of
// Lumen (Wright, "Radiance Caching for Real-Time Global Illumination", SIGGRAPH 2021):
// few places with many rays, instead of one ray in every pixel, because the light that
// comes round changes slowly over a surface and quickly over the directions.
const int RAYS = 8;
#define TILE int(F.probe_size)

// The direction of a texel of the map around a normal; every texel stands for as much
// of the half sphere. All probes of a frame have the same directions.
vec3 probe_way(ivec2 texel, vec3 normal) {
	vec2 u = (vec2(texel) + fract(vec2(0.5) + float(F.number & 63u) * vec2(0.7548776662, 0.5698402909))) / float(RAYS);
	float r = sqrt(max(1.0 - u.x * u.x, 0.0));
	return around(normal) * vec3(r * cos(TAU * u.y), r * sin(TAU * u.y), u.x);
}
// The texel that a direction lies in.
ivec2 probe_texel(vec3 dir, vec3 normal) {
	vec3 d = dir * around(normal);
	return clamp(ivec2(vec2(d.z, fract(atan(d.y, d.x) / TAU)) * float(RAYS)), ivec2(0), ivec2(RAYS - 1));
}
// The pixel of a tile that has the probe, another one every frame.
ivec2 probe_pixel(ivec2 probe) {
	vec2 u = fract(vec2(0.5) + float(F.number & 255u) * vec2(0.8191725134, 0.6710436067));
	return min(probe * TILE + ivec2(u * float(TILE)), ivec2(F.size) - 1);
}
// What a probe remembers of its normal, in one number; 0 is no probe. It is a whole number
// that a float holds exactly. The bits of a packed normal as they are would sometimes make a
// float that the card does not keep: near 0, or none at all.
float normal_kept(vec3 n) {
	uvec2 e = uvec2(round((octa(n) * 0.5 + 0.5) * 4094.0));
	return float(1u + e.x + e.y * 4095u);
}
vec3 kept_normal(float kept) {
	uint n = uint(kept) - 1u;
	return from_octa(vec2(n % 4095u, n / 4095u) / 4094.0 * 2.0 - 1.0);
}

// Where the surface has more to it than one probe in a tile can tell, sonde_bij.comp lays
// extra ones. In the pictures of the probes they follow after the ordinary ones. Those of
// one tile lie together, so one number per tile says where: the first, and how many.
const int MORE = 8;
ivec2 ordinary_probes() { return (ivec2(F.size) + TILE - 1) / TILE; }
int room_for_more() { ivec2 n = ordinary_probes(); return n.x * n.y; }
ivec2 extra_probe(int i) { int wide = ordinary_probes().x; return ivec2(i % wide, ordinary_probes().y + i / wide); }
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer Extras { uint x, y, z, count, groups, one, too; };
#define EXTRAS Extras(F.cache_list + 64)

// How well the light at a probe stands for that at a place: not when it lies on another
// surface, or one that is turned another way.
float fits(vec4 spot, vec3 place, vec3 normal, float far) {
	if (spot.w == 0.0) {
		return 0.0;
	}
	return exp(-abs(dot(spot.xyz - place, normal)) / (0.008 * far + 0.03)) * pow(max(dot(kept_normal(spot.w), normal), 0.0), 8.0);
}
// Of the four ordinary probes around a place on the screen, the share of one of them.
float share_of(ivec2 corner, vec2 f) { return ((corner.x == 1 ? f.x : 1.0 - f.x) + 0.01) * ((corner.y == 1 ? f.y : 1.0 - f.y) + 0.01); }
// How far an extra probe reaches over the screen.
float share_of_extra(vec2 pixels) { return 0.5 * (1.0 - smoothstep(4.0, 14.0, length(pixels))); }
// Below this there is no probe worth asking.
const float ENOUGH = 0.12;
