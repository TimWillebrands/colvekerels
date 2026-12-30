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
// The pixel of a tile that has the probe, another one every frame.
ivec2 probe_pixel(ivec2 probe) {
	vec2 u = fract(vec2(0.5) + float(F.number & 255u) * vec2(0.8191725134, 0.6710436067));
	return min(probe * TILE + ivec2(u * float(TILE)), ivec2(F.size) - 1);
}
