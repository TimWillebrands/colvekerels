// Paint in texels (docs/design.md, rule 1). What the ground paints in a
// shader is laid in the same grid as the paint of the models: TEXELS to the
// metre, each texel one tone and a little different from the next.

const float TEXELS = 64.0;

float korrel_hash(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	return float((n ^ (n >> 13u)) & 65535u) / 65535.0;
}

// How much of the grid still shows: 1 near, 0 where a texel is smaller than a
// pixel and the grid would only shimmer.
float texels_seen(float metres_per_pixel) {
	return 1.0 - smoothstep(0.6, 1.4, metres_per_pixel * TEXELS);
}

// `at` (metres) moved to the middle of its texel; far away, `at` itself.
vec2 in_texels(vec2 at, float metres_per_pixel) {
	vec2 middle = (floor(at * TEXELS) + 0.5) / TEXELS;
	return mix(at, middle, texels_seen(metres_per_pixel));
}

// The grain of the paint at a place, -1 to 1: another value for every texel,
// and strokes a few texels long that lie along x.
float grain(vec2 at, float metres_per_pixel) {
	vec2 cell = floor(at * TEXELS);
	float speck = korrel_hash(cell) - 0.5;
	float stroke = korrel_hash(floor(cell / vec2(5.0, 2.0)) + 91.0) - 0.5;
	return (speck * 0.9 + stroke * 1.1) * texels_seen(metres_per_pixel);
}
