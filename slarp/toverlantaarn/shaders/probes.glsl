// Screen probes: one in every tile of the screen, on the surface that is visible there,
// with the incoming radiance from 8 by 8 directions. This is the final gather of Lumen
// (Wright, "Radiance Caching for Real-Time Global Illumination", SIGGRAPH 2021): many rays
// from few positions, instead of one ray from every pixel, because indirect light varies
// slowly over a surface and quickly over the directions.
const int PROBE_RESOLUTION = 8;
#define PROBE_TILE int(F.probe_tile_size)

// The direction of a texel, around a normal. Every texel covers the same solid angle of the
// hemisphere. All probes of a frame have the same directions.
vec3 probe_ray(ivec2 texel, vec3 normal) {
	vec2 u = (vec2(texel) + fract(vec2(0.5) + float(F.frame_index & 63u) * vec2(0.7548776662, 0.5698402909))) / float(PROBE_RESOLUTION);
	float r = sqrt(max(1.0 - u.x * u.x, 0.0));
	return tangent_basis(normal) * vec3(r * cos(TAU * u.y), r * sin(TAU * u.y), u.x);
}
// Whether a probe has the radiance from this texel. To economise it has only half of them in a
// frame, like the white fields of a chessboard, and in the next frame the black ones.
bool probe_has(ivec2 texel) { return F.economy == 0u || ((texel.x + texel.y + int(F.frame_index)) & 1) == 0; }
// The texel that a direction lies in.
ivec2 probe_texel(vec3 dir, vec3 normal) {
	vec3 d = dir * tangent_basis(normal);
	return clamp(ivec2(vec2(d.z, fract(atan(d.y, d.x) / TAU)) * float(PROBE_RESOLUTION)), ivec2(0), ivec2(PROBE_RESOLUTION - 1));
}
// The pixel of a tile that its probe is placed on. It is jittered every frame.
ivec2 probe_pixel(ivec2 probe) {
	vec2 u = fract(vec2(0.5) + float(F.frame_index & 255u) * vec2(0.8191725134, 0.6710436067));
	return min(probe * PROBE_TILE + ivec2(u * float(PROBE_TILE)), ivec2(F.render_size) - 1);
}
// Packs the normal of a probe into one float, where 0 means that there is no probe. It is a
// whole number that a float holds exactly. The raw bits of a packed normal could be a
// denormal or a NaN, which the GPU does not preserve.
float pack_normal(vec3 n) {
	uvec2 e = uvec2(round((octa_encode(n) * 0.5 + 0.5) * 4094.0));
	return float(1u + e.x + e.y * 4095u);
}
vec3 unpack_normal(float packed_normal) {
	uint n = uint(packed_normal) - 1u;
	return octa_decode(vec2(n % 4095u, n / 4095u) / 4094.0 * 2.0 - 1.0);
}

// Adaptive probes. probe_place.comp adds them where one probe per tile does not cover every
// surface in it. In the probe textures they come after the uniform ones. The adaptive
// probes of a tile are contiguous, so one number per tile addresses them: the first, and
// how many.
const int MAX_ADAPTIVE = 8;
ivec2 uniform_probes() { return (ivec2(F.render_size) + PROBE_TILE - 1) / PROBE_TILE; }
int adaptive_capacity() { ivec2 n = uniform_probes(); return n.x * n.y; }
ivec2 adaptive_probe(int i) { int columns = uniform_probes().x; return ivec2(i % columns, uniform_probes().y + i / columns); }
layout(buffer_reference, scalar, buffer_reference_align = 4) buffer AdaptiveArgs { uint x, y, z, count, groups_x, groups_y, groups_z; };
#define ADAPTIVE_ARGS AdaptiveArgs(F.cache_args + 64)

// How well a probe represents a position: not when it lies on another plane, or when its
// normal is turned another way.
float probe_weight(vec4 probe, vec3 position, vec3 normal, float dist) {
	if (probe.w == 0.0) {
		return 0.0;
	}
	return exp(-abs(dot(probe.xyz - position, normal)) / (0.008 * dist + 0.03)) * pow(max(dot(unpack_normal(probe.w), normal), 0.0), 8.0);
}
// The bilinear weight of one of the four uniform probes around a screen position.
float bilinear_weight(ivec2 corner, vec2 f) { return ((corner.x == 1 ? f.x : 1.0 - f.x) + 0.01) * ((corner.y == 1 ? f.y : 1.0 - f.y) + 0.01); }
// The weight of an adaptive probe by its distance on the screen, in pixels.
float adaptive_weight(vec2 pixels) { return 0.5 * (1.0 - smoothstep(4.0, 14.0, length(pixels))); }
// Below this total weight the probes do not cover a surface.
const float MIN_WEIGHT = 0.12;
