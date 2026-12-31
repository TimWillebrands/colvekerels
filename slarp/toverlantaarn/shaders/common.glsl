// Shared by every shader of the lantern: the bindless texture table, the frame constants
// and small helpers. The CPU side is gpu.slarp and blocks.slarp.
#extension GL_EXT_buffer_reference2 : require
#extension GL_EXT_scalar_block_layout : require
#extension GL_EXT_shader_explicit_arithmetic_types_int64 : require
#extension GL_EXT_nonuniform_qualifier : require
#extension GL_EXT_shader_image_load_formatted : require
#extension GL_EXT_samplerless_texture_functions : require
#extension GL_EXT_control_flow_attributes : require
#include "blocks.glsl"

layout(push_constant, scalar) uniform PushConstants { FrameConstantsBuffer frame; int a, b, c, d, e, f, g; } pc;
#define F pc.frame.at[0]
#define HOUR HourBuffer(F.hour).at[0]
#define SKY SkyBuffer(F.sky).at[0]

layout(set = 0, binding = 0) uniform texture2D textures[];
layout(set = 0, binding = 0) uniform utexture2D textures_u[];
layout(set = 0, binding = 0) uniform texture3D textures_3d[];
layout(set = 0, binding = 1) uniform image2D images[];
layout(set = 0, binding = 1) uniform uimage2D images_u[];
layout(set = 0, binding = 1) uniform image3D images_3d[];
layout(set = 0, binding = 2) uniform sampler samplers[4];
const int NEAREST_CLAMP = 0, LINEAR_CLAMP = 1, LINEAR_REPEAT = 2, NEAREST_REPEAT = 3;

// Fetch a texel, sample bilinearly or write a texel of a frame texture, by its name in
// FrameConstants.
#define FETCH(name, pixel) texelFetch(textures[F.name], ivec2(pixel), 0)
#define SAMPLE(name, uv) textureLod(sampler2D(textures[F.name], samplers[LINEAR_CLAMP]), uv, 0.0)
#define STORE(name, pixel, value) imageStore(images[F.name], ivec2(pixel), value)

// Whether this pixel has a turn. To economise, blocks of 8 by 4 pixels take turns for the rays
// that a filter can do without for a frame. A block is what a GPU does at once, so it is done
// sooner when none of it has a ray. The turns follow the Thue-Morse sequence, 0110 1001: in
// strict alternation a pixel would only ever see one half of the subpixel jitter, whose x is
// below a half in every even frame.
bool has_turn(ivec2 pixel) { return F.economy == 0u || (((pixel.x >> 3) + (pixel.y >> 2) + bitCount(F.frame_index)) & 1) == 0; }
// In `shadow_raw` where a pixel had no turn.
const float NO_SHADOW_RAY = -1.0;
// Which of every two by two pixels has a reflection in this frame, with `quarter_reflections`.
ivec2 reflection_turn() { uint n = F.frame_index & 3u; return ivec2(n & 1u, (n ^ (n >> 1u)) & 1u); }
// Added to `debug_view`: the indirect light comes from reference.comp, the path tracer.
const uint REFERENCE_VIEW = 32u;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float RAY_MAX = 1000.0;

float squared(float x) { return x * x; }
float luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float max_component(vec3 c) { return max(c.r, max(c.g, c.b)); }

// --- random numbers ----------------------------------------------------------

uint rng_state;
uint pcg_hash(uint n) {
	n = n * 747796405u + 2891336453u;
	n = ((n >> ((n >> 28u) + 4u)) ^ n) * 277803737u;
	return (n >> 22u) ^ n;
}
// PCG, with a sequence of its own for every pixel, frame and pass.
void seed_rng(uvec2 pixel, uint pass) {
	rng_state = pcg_hash(pixel.x + pcg_hash(pixel.y + pcg_hash(F.frame_index * 16u + pass)));
}
float rand() {
	rng_state = rng_state * 747796405u + 2891336453u;
	uint n = ((rng_state >> ((rng_state >> 28u) + 4u)) ^ rng_state) * 277803737u;
	return float(((n >> 22u) ^ n) >> 8u) / 16777216.0;
}
vec2 rand2() { float x = rand(); return vec2(x, rand()); }
// Two blue-noise values for a pixel, shifted every frame along the R2 sequence. They are
// spread evenly over neighbouring pixels and over frames, so filters remove the noise
// easily.
vec2 blue_noise(uvec2 pixel, uint kind) {
	vec2 tile_noise = texelFetch(textures[F.blue_noise], ivec2((pixel + uvec2(kind * 37u, kind * 17u)) & 127u), 0).xy;
	return fract(tile_noise + float((F.frame_index + kind * 7u) & 63u) * vec2(0.7548776662, 0.5698402909));
}

// Value noise: a hash for every cell, interpolated in between.
float cell_hash(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	return float((n ^ (n >> 13u)) & 65535u) / 65535.0;
}
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell_hash(i), cell_hash(i + vec2(1.0, 0.0)), u.x), mix(cell_hash(i + vec2(0.0, 1.0)), cell_hash(i + vec2(1.0)), u.x), u.y);
}

// --- directions --------------------------------------------------------------

vec2 octa_wrap(vec2 v) { return (1.0 - abs(v.yx)) * mix(vec2(-1.0), vec2(1.0), greaterThanEqual(v, vec2(0.0))); }
vec2 octa_encode(vec3 n) {
	n /= abs(n.x) + abs(n.y) + abs(n.z);
	return n.z >= 0.0 ? n.xy : octa_wrap(n.xy);
}
vec3 octa_decode(vec2 e) {
	vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	if (n.z < 0.0) {
		n.xy = octa_wrap(n.xy);
	}
	return normalize(n);
}
vec3 octa_decode(uint bits) { return octa_decode(unpackSnorm2x16(bits)); }

mat3 tangent_basis(vec3 n) {
	float s = n.z >= 0.0 ? 1.0 : -1.0;
	float a = -1.0 / (s + n.z);
	float b = n.x * n.y * a;
	return mat3(vec3(1.0 + s * n.x * n.x * a, s * b, -s * n.x), vec3(b, s + n.y * n.y * a, -n.y), n);
}
vec3 sample_cosine_hemisphere(vec3 n, vec2 u) {
	float r = sqrt(u.x);
	float a = TAU * u.y;
	return tangent_basis(n) * vec3(r * cos(a), r * sin(a), sqrt(max(0.0, 1.0 - u.x)));
}
// A direction in a cone around d. `spread` is the sine of its half angle.
vec3 sample_cone(vec3 d, float spread, vec2 u) {
	float r = spread * sqrt(u.x);
	float a = TAU * u.y;
	return normalize(tangent_basis(d) * vec3(r * cos(a), r * sin(a), sqrt(1.0 - r * r)));
}

// --- the camera --------------------------------------------------------------

// The view ray through a screen uv, with (0, 0) at the top left. Its component along the
// camera's forward axis is 1, so times the view depth it gives the position.
vec3 view_ray(vec2 uv) { vec2 p = uv * 2.0 - 1.0; return F.camera_forward + F.camera_right * p.x - F.camera_up * p.y; }
vec3 prev_view_ray(vec2 uv) { vec2 p = uv * 2.0 - 1.0; return F.prev_camera_forward + F.prev_camera_right * p.x - F.prev_camera_up * p.y; }
vec2 world_to_uv(vec3 position) {
	vec4 p = F.view_proj * vec4(position, 1.0);
	return p.w <= 0.0 ? vec2(-1.0) : p.xy / p.w * vec2(0.5, -0.5) + 0.5;
}
vec2 world_to_prev_uv(vec3 position) {
	vec4 p = F.prev_view_proj * vec4(position, 1.0);
	return p.w <= 0.0 ? vec2(-1.0) : p.xy / p.w * vec2(0.5, -0.5) + 0.5;
}

// --- G-buffer ----------------------------------------------------------------

const uint SURFACE_SKY = 0u, SURFACE_ROUGH = 1u, SURFACE_GLOSSY = 2u, SURFACE_WATER = 3u;

struct Surface {
	vec3 position;
	vec3 normal;		// shading normal, from the normal map
	vec3 geometric_normal;	// of the triangle
	vec3 albedo;
	vec3 emission;
	float roughness;
	float specular;
	float translucency;		// share of the light from behind that shines through
	float depth;		// view depth; 0 is the sky
	uint kind;
};
// The albedo is stored as a square root, which spends its 8 bits where the eye sees steps.
Surface load_surface(ivec2 pixel) {
	Surface s;
	s.depth = texelFetch(textures[F.depth], pixel, 0).x;
	vec4 normals = texelFetch(textures[F.normals], pixel, 0);
	vec4 params = texelFetch(textures[F.material_params], pixel, 0);
	vec4 encoded_albedo = texelFetch(textures[F.albedo], pixel, 0);
	s.normal = octa_decode(normals.xy);
	s.geometric_normal = octa_decode(normals.zw);
	s.albedo = encoded_albedo.rgb * encoded_albedo.rgb;
	s.roughness = params.x;
	s.specular = params.y;
	s.translucency = params.z;
	s.kind = uint(params.w * 255.0 + 0.5);
	s.emission = texelFetch(textures[F.emission], pixel, 0).rgb;
	s.position = F.camera_pos + view_ray((vec2(pixel) + 0.5 + F.jitter) / vec2(F.render_size)) * s.depth;
	return s;
}
bool in_bounds(ivec2 pixel) { return all(greaterThanEqual(pixel, ivec2(0))) && all(lessThan(pixel, ivec2(F.render_size))); }
// Disocclusion test: whether a pixel of the previous frame showed the same surface.
// `expected` is the view depth that this surface had then.
bool history_matches(ivec2 pixel, float expected, vec3 geometric_normal) {
	return in_bounds(pixel) && abs(FETCH(prev_depth, pixel).x - expected) <= 0.02 * expected + 0.03
			&& dot(octa_decode(FETCH(prev_normals, pixel).zw), geometric_normal) >= 0.8;
}

// --- specular ----------------------------------------------------------------

float fresnel_schlick(float f0, float cosine) { float m = 1.0 - clamp(cosine, 0.0, 1.0); return f0 + (1.0 - f0) * m * m * m * m * m; }
// F0 from Godot's `specular`, where 0.5 is 4%.
float f0_from_specular(float specular) { return 0.08 * specular; }
// GGX with an approximate Smith term, times the cosine to the light. Light values are, as
// in Godot, the radiance that a white diffuse surface reflects, so the 1/PI of a Lambertian
// surface is already in them. That is why this has no 1/PI of its own.
float specular_ggx(vec3 n, vec3 v, vec3 l, float roughness, float f0) {
	vec3 h = normalize(v + l);
	float a = max(roughness * roughness, 0.002);
	float nl = clamp(dot(n, l), 0.0, 1.0), nv = max(dot(n, v), 0.001), nh = clamp(dot(n, h), 0.0, 1.0);
	float d = a * a / (squared(nh * nh * (a * a - 1.0) + 1.0));
	float g = 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.0001);
	return min(d * g * fresnel_schlick(f0, dot(l, h)) * nl, 60.0);
}
