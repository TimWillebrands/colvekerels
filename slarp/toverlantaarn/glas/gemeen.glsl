// What every shader of the lantern shares: the table of pictures, the block of the
// frame, and small tools. The other side of it is gpu.slarp and blokken.slarp.
#extension GL_EXT_buffer_reference2 : require
#extension GL_EXT_scalar_block_layout : require
#extension GL_EXT_shader_explicit_arithmetic_types_int64 : require
#extension GL_EXT_nonuniform_qualifier : require
#extension GL_EXT_shader_image_load_formatted : require
#extension GL_EXT_samplerless_texture_functions : require
#extension GL_EXT_control_flow_attributes : require
#include "blokken.glsl"

layout(push_constant, scalar) uniform Told { Frames frame; int a, b, c, d, e, f, g; } told;
#define F told.frame.at[0]
#define HOUR Hours(F.hour).at[0]
#define SKY Skys(F.sky).at[0]

layout(set = 0, binding = 0) uniform texture2D pictures[];
layout(set = 0, binding = 0) uniform utexture2D pictures_u[];
layout(set = 0, binding = 0) uniform texture3D volumes[];
layout(set = 0, binding = 1) uniform image2D drawn[];
layout(set = 0, binding = 1) uniform uimage2D drawn_u[];
layout(set = 0, binding = 1) uniform image3D drawn_volumes[];
layout(set = 0, binding = 2) uniform sampler samplers[4];
const int NEAREST = 0, SMOOTH = 1, SMOOTH_AROUND = 2, NEAREST_AROUND = 3;

// A pixel, a smooth sample, and writing one: by the name that the frame has for it.
#define FETCH(name, at) texelFetch(pictures[F.name], ivec2(at), 0)
#define SAMPLE(name, uv) textureLod(sampler2D(pictures[F.name], samplers[SMOOTH]), uv, 0.0)
#define STORE(name, at, value) imageStore(drawn[F.name], ivec2(at), value)

// Added to `look`: the round light comes from ijk.comp, which is slow and right.
const uint EXACT = 32u;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float FAR = 1000.0;

float squared(float x) { return x * x; }
float bright(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float highest(vec3 c) { return max(c.r, max(c.g, c.b)); }

// --- chance ------------------------------------------------------------------

uint dice_state;
uint mixed(uint n) {
	n = n * 747796405u + 2891336453u;
	n = ((n >> ((n >> 28u) + 4u)) ^ n) * 277803737u;
	return (n >> 22u) ^ n;
}
// Every pixel, frame and pass its own row of numbers.
void throw_dice(uvec2 pixel, uint pass) {
	dice_state = mixed(pixel.x + mixed(pixel.y + mixed(F.number * 16u + pass)));
}
float dice() {
	dice_state = dice_state * 747796405u + 2891336453u;
	uint n = ((dice_state >> ((dice_state >> 28u) + 4u)) ^ dice_state) * 277803737u;
	return float(((n >> 22u) ^ n) >> 8u) / 16777216.0;
}
vec2 dice2() { float x = dice(); return vec2(x, dice()); }
// Two numbers for a pixel that lie evenly over its neighbours and over the frames:
// noise that the eye and a filter both take away easily.
vec2 even_dice(uvec2 pixel, uint kind) {
	vec2 still = texelFetch(pictures[F.noise], ivec2((pixel + uvec2(kind * 37u, kind * 17u)) & 127u), 0).xy;
	return fract(still + float((F.number + kind * 7u) & 63u) * vec2(0.7548776662, 0.5698402909));
}

// Smooth chance over a plane: a number for every cell, and between them what lies between.
float cell_hash(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	return float((n ^ (n >> 13u)) & 65535u) / 65535.0;
}
float soft_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell_hash(i), cell_hash(i + vec2(1.0, 0.0)), u.x), mix(cell_hash(i + vec2(0.0, 1.0)), cell_hash(i + vec2(1.0)), u.x), u.y);
}

// --- directions --------------------------------------------------------------

vec2 fold(vec2 v) { return (1.0 - abs(v.yx)) * mix(vec2(-1.0), vec2(1.0), greaterThanEqual(v, vec2(0.0))); }
vec2 octa(vec3 n) {
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	return n.z >= 0.0 ? n.xy : fold(n.xy);
}
vec3 from_octa(vec2 e) {
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	if (n.z < 0.0) {
		n.xy = fold(n.xy);
	}
	return normalize(n);
}
vec3 from_octa(uint bits) { return from_octa(unpackSnorm2x16(bits)); }

mat3 around(vec3 n) {
	float s = n.z >= 0.0 ? 1.0 : -1.0;
	float a = -1.0 / (s + n.z);
	float b = n.x * n.y * a;
	return mat3(vec3(1.0 + s * n.x * n.x * a, s * b, -s * n.x), vec3(b, s + n.y * n.y * a, -n.y), n);
}
vec3 in_cosine(vec3 n, vec2 u) {
	float r = sqrt(u.x);
	float a = TAU * u.y;
	return around(n) * vec3(r * cos(a), r * sin(a), sqrt(max(0.0, 1.0 - u.x)));
}
// In a cone around d, with `spread` the sine of its half angle.
vec3 in_cone(vec3 d, float spread, vec2 u) {
	float r = spread * sqrt(u.x);
	float a = TAU * u.y;
	return normalize(around(d) * vec3(r * cos(a), r * sin(a), sqrt(1.0 - r * r)));
}

// --- the camera --------------------------------------------------------------

// The way from the eye through a place on the screen, 0 to 1 from the left top.
// Its length is 1 along the middle of the view, so times `far` it is the place.
vec3 way(vec2 uv) { vec2 p = uv * 2.0 - 1.0; return F.ahead + F.right * p.x - F.up * p.y; }
vec3 way_before(vec2 uv) { vec2 p = uv * 2.0 - 1.0; return F.ahead_before + F.right_before * p.x - F.up_before * p.y; }
vec2 on_screen(vec3 place) {
	vec4 p = F.clip * vec4(place, 1.0);
	return p.w <= 0.0 ? vec2(-1.0) : p.xy / p.w * vec2(0.5, -0.5) + 0.5;
}
vec2 on_screen_before(vec3 place) {
	vec4 p = F.clip_before * vec4(place, 1.0);
	return p.w <= 0.0 ? vec2(-1.0) : p.xy / p.w * vec2(0.5, -0.5) + 0.5;
}

// --- what a pixel shows ------------------------------------------------------

const uint NOTHING = 0u, PAINTED = 1u, WET = 2u, WATER = 3u;

struct Surface {
	vec3 place;
	vec3 normal;		// with the relief of the paint
	vec3 flat_normal;	// of the triangle
	vec3 albedo;
	vec3 glow;
	float rough;
	float specular;
	float thin;		// how much light shines through it from behind
	float far;		// along the middle of the view; 0 is the sky
	uint kind;
};
// Albedo is kept as a square root, which spends its 8 bits where the eye does.
Surface surface_at(ivec2 at) {
	Surface s;
	s.far = texelFetch(pictures[F.far], at, 0).x;
	vec4 normals = texelFetch(pictures[F.normals], at, 0);
	vec4 stuff = texelFetch(pictures[F.stuff], at, 0);
	vec4 paint = texelFetch(pictures[F.albedo], at, 0);
	s.normal = from_octa(normals.xy);
	s.flat_normal = from_octa(normals.zw);
	s.albedo = paint.rgb * paint.rgb;
	s.rough = stuff.x;
	s.specular = stuff.y;
	s.thin = stuff.z;
	s.kind = uint(stuff.w * 255.0 + 0.5);
	s.glow = texelFetch(pictures[F.glow], at, 0).rgb;
	s.place = F.eye + way((vec2(at) + 0.5 + F.jitter) / vec2(F.size)) * s.far;
	return s;
}
bool inside(ivec2 at) { return all(greaterThanEqual(at, ivec2(0))) && all(lessThan(at, ivec2(F.size))); }
// Whether a pixel of the frame before showed the same surface. `expected` is how far off that was then.
bool same_before(ivec2 there, float expected, vec3 flat_normal) {
	return inside(there) && abs(FETCH(far_before, there).x - expected) <= 0.02 * expected + 0.03
			&& dot(from_octa(FETCH(normals_before, there).zw), flat_normal) >= 0.8;
}

// --- shine -------------------------------------------------------------------

float schlick(float f0, float cosine) { float m = 1.0 - clamp(cosine, 0.0, 1.0); return f0 + (1.0 - f0) * m * m * m * m * m; }
// Godot's `specular` of 0.5 is a reflectance of 4%.
float reflectance(float specular) { return 0.08 * specular; }
// GGX, times the cosine to the light. Lamps and the sun are told in the light that a
// white wall throws back, in which the 1/PI of a dull surface is already counted; so it
// is without its own 1/PI.
float glint(vec3 n, vec3 v, vec3 l, float rough, float f0) {
	vec3 h = normalize(v + l);
	float a = max(rough * rough, 0.002);
	float nl = clamp(dot(n, l), 0.0, 1.0), nv = max(dot(n, v), 0.001), nh = clamp(dot(n, h), 0.0, 1.0);
	float d = a * a / (squared(nh * nh * (a * a - 1.0) + 1.0));
	float g = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
	return min(d * g * schlick(f0, dot(l, h)) * nl, 60.0);
}
