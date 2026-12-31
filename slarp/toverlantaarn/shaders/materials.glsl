// The materials: evaluates the surface at a hit, for primary and secondary rays alike. They
// are the shaders of sfeer/ and bouwdoos/ that Godot shows in the editor. Keep the two
// alike where they do the same.
#include "common.glsl"
#include "weather.glsl"

const uint MODEL = 0u, LAND = 1u, VELD = 2u, KEIEN = 3u, STIL_WATER = 4u, ZEE = 5u, STANDARD = 6u, STER = 7u, STREEP = 8u, MOTE = 9u;
const uint ALPHA_TESTED = 1u;

layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer ModelMaterialRef { MaterialHeader header; ModelMaterial params; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer LandMaterialRef { MaterialHeader header; LandMaterial params; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer KeienMaterialRef { MaterialHeader header; KeienMaterial params; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer WaterMaterialRef { MaterialHeader header; WaterMaterial params; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer StandardMaterialRef { MaterialHeader header; StandardMaterial params; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer SterMaterialRef { MaterialHeader header; SterMaterial params; };
const int MATERIAL_SIZE = 256;
uint64_t material_address(uint n) { return F.materials + uint64_t(n * MATERIAL_SIZE); }

// The surface at a ray hit.
struct HitSurface {
	vec3 position;
	vec3 object_position;		// in the space of the instance
	vec3 geometric_normal;	// of the triangle, facing the ray origin
	vec3 ray_dir;		// the direction of the ray that hit it
	vec3 normal;		// interpolated over the vertices, facing the ray origin
	vec2 uv;
	vec2 extra;		// how high above the foot, and a number for its facet
	vec4 atlas_rect;		// its tile in the atlas
	vec4 tint;
	vec3 grad_u;		// the gradients of u and v in world space, in 1/m
	vec3 grad_v;
	float footprint;		// the size of a pixel on it, in metres
	vec3 origin;		// of the instance
	float variation;
	float seed;
	uint material;
};
struct MaterialSample {
	vec3 albedo;
	vec3 normal;
	vec3 emission;
	float roughness;
	float specular;
	uint kind;
	float translucency;		// share of the light from behind that shines through
};

// Surfaces smoother than this get reflection rays.
#define SURFACE_CLASS(roughness) ((roughness) < 0.75 ? SURFACE_GLOSSY : SURFACE_ROUGH)

// --- grain in texels: sfeer/korrel.gdshaderinc -------------------------------

const float TEXELS = 64.0;
float texels_seen(float footprint) { return 1.0 - smoothstep(0.6, 1.4, footprint * TEXELS); }
vec2 in_texels(vec2 at, float footprint) { return mix(at, (floor(at * TEXELS) + 0.5) / TEXELS, texels_seen(footprint)); }
float grain(vec2 at, float footprint) {
	float seen = texels_seen(footprint);
	if (seen <= 0.0) {
		return 0.0;
	}
	vec2 cell = floor(at * TEXELS);
	float speck = cell_hash(cell) - 0.5;
	float stroke = cell_hash(floor(cell / vec2(5.0, 2.0)) + 91.0) - 0.5;
	return (speck * 0.9 + stroke * 1.1) * seen;
}

// --- sfeer/model.gdshader ----------------------------------------------------

vec3 to_srgb(vec3 c) { return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }
vec3 to_linear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }
float position_hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float blotch(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(position_hash(i), position_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				mix(position_hash(i + vec3(0.0, 1.0, 0.0)), position_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(position_hash(i + vec3(0.0, 0.0, 1.0)), position_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				mix(position_hash(i + vec3(0.0, 1.0, 1.0)), position_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
vec3 spirit_emission(vec3 c, ModelMaterial m) {
	float top = max(m.spirit_eye_glow, m.spirit_glow);
	float rest = m.spirit_glow / top;
	float cyan = clamp((min(c.g, c.b) - c.r - 0.12) / 0.2, 0.0, 1.0) * clamp((max(c.g, c.b) - 0.4) / 0.25, 0.0, 1.0);
	float grey = 1.0 - clamp((max_component(c) - min(c.r, min(c.g, c.b))) * 2.5, 0.0, 1.0);
	vec3 inner = to_srgb(m.spirit_light) * ((0.35 + luminance(c)) * grey * rest);
	vec3 body = clamp(inner + c * (rest * (1.0 - grey) * 0.5), 0.0, 1.0);
	return to_linear(mix(body, c, cyan)) * top;
}
vec4 sample_tile(uint texture_index, vec2 uv, vec4 atlas_rect, float level, vec2 size) {
	vec2 margin = min(0.5 * exp2(ceil(level)) / size, (atlas_rect.zw - atlas_rect.xy) * 0.5);
	return textureLod(nonuniformEXT(sampler2D(textures[texture_index], samplers[NEAREST_CLAMP])), clamp(uv, atlas_rect.xy + margin, atlas_rect.zw - margin), level);
}
vec4 tile_rect(HitSurface s, vec2 tiles) {
	if (s.atlas_rect.z <= s.atlas_rect.x || s.atlas_rect.w <= s.atlas_rect.y) {
		vec2 low = floor(s.uv * tiles) / tiles;
		return vec4(low, low + 1.0 / tiles);
	}
	return s.atlas_rect;
}

// The room behind a window (interior mapping): the ray goes on through the pane into a box
// with a candle in it. `cell` is the place in the tile, 0 to 1. Gives the light that comes
// out of the pane there, and tilts `normal`, because no two pieces of old glass lie in one
// plane.
vec3 room_light(HitSurface s, vec4 atlas_rect, vec2 cell, float seed, float waver, ModelMaterial m, inout vec3 normal) {
	const vec2 QUARREL = vec2(0.115, 0.15);		// a piece of glass between the lead, in metres
	vec3 across = normalize(s.grad_u), down = normalize(s.grad_v);
	vec2 tile = (atlas_rect.zw - atlas_rect.xy) / max(vec2(length(s.grad_u), length(s.grad_v)), vec2(0.0001));
	// Metres from the middle of the tile, y up, z into the room.
	vec2 pane = (cell - 0.5) * tile;
	float up = down.y > 0.0 ? 1.0 : -1.0;
	vec3 from = vec3(pane.x, pane.y * up, 0.0);
	vec3 dir = vec3(dot(s.ray_dir, across), dot(s.ray_dir, down) * up, max(-dot(s.ray_dir, s.geometric_normal), 0.05));

	// The lead, on the texels of the paint, in a lattice of lozenges.
	vec2 texel = in_texels(pane, s.footprint);
	vec2 lattice = vec2(texel.x / QUARREL.x + texel.y / QUARREL.y, texel.x / QUARREL.x - texel.y / QUARREL.y);
	vec2 quarrel = floor(lattice), inside = abs(fract(lattice) - 0.5);
	float lead = smoothstep(0.38, 0.44, max(inside.x, inside.y)) * (1.0 - smoothstep(0.015, 0.08, s.footprint));
	float glass = cell_hash(quarrel + seed * 57.0);
	normal = normalize(normal + (across * (glass - 0.5) + down * (cell_hash(quarrel + 31.0) - 0.5)) * 0.16);
	// It bends what is behind it a little.
	from.xy += (vec2(glass, cell_hash(quarrel + 13.0)) - 0.5) * 0.05;

	vec3 low = vec3(-1.3, -1.35, 0.0), high = vec3(1.3, 0.95, m.room);
	vec3 t = max((low - from) / dir, (high - from) / dir);
	float t_wall = min(t.x, min(t.y, t.z));
	vec3 wall = from + dir * t_wall;
	vec3 wall_normal = t_wall == t.z ? vec3(0.0, 0.0, -1.0) : t_wall == t.x ? vec3(-sign(dir.x), 0.0, 0.0) : vec3(0.0, -sign(dir.y), 0.0);
	float seed2 = fract(seed * 17.31), seed3 = fract(seed * 91.7), seed4 = fract(seed * 43.1);
	// The candle stands on a table a little below the sill, somewhere in the room.
	vec3 candle = vec3((seed2 - 0.5) * 1.3, -0.32 + 0.2 * seed3, m.room * (0.3 + 0.35 * seed4));
	vec3 to_candle = candle - wall;
	float r2 = dot(to_candle, to_candle);
	// Plaster, darker boards underfoot, and beams under the ceiling.
	float paint = wall_normal.y > 0.5 ? 0.35 : wall_normal.y < -0.5 ? 0.3 + 0.35 * step(0.35, fract(wall.x * 2.2 + seed)) : 0.85;
	// A deeper room has more light in it, so that its back wall is not black.
	float light = 0.07 + paint * (max(dot(wall_normal, to_candle) * inversesqrt(r2), 0.0) + 0.12) * 0.55 * m.room * m.room / (r2 + 0.2);
	// The flame, and its glow in the old glass.
	float along = dot(candle - from, dir) / dot(dir, dir);
	vec3 miss = from + dir * along - candle;
	float d2 = dot(miss, miss);
	light += 14.0 * exp(-d2 / 0.0015) + 1.6 * exp(-d2 / 0.03) + 0.5 * exp(-d2 / 0.25);
	// One window in twelve has somebody in it, between the candle and the glass.
	if (seed3 > 0.917) {
		vec2 at = from.xy + dir.xy * (0.5 / dir.z) - vec2((seed4 - 0.5) * 0.5 + 0.05 * sin(F.time * 0.35 + seed * 40.0), 0.0);
		float head = length((at - vec2(0.0, 0.1)) / vec2(0.1, 0.14)), body = length((at - vec2(0.0, -0.62)) / vec2(0.3, 0.58));
		light *= 0.06 + 0.94 * smoothstep(0.92, 1.12, min(head, body));
	}
	// Curtains: cloth that the light comes through.
	float curtain = 0.5 * tile.x - (seed4 > 0.45 ? 0.16 + 0.2 * seed2 : -1.0) - 0.02 * sin(pane.y * 9.0);
	if (abs(from.x) > curtain) {
		light = mix(light, 0.42 + 0.14 * sin(from.x * 70.0 + seed * 9.0), 0.8);
	}
	// Some have a good fire in there and some a stub of tallow.
	light *= mix(0.45, 1.15, seed) * (0.85 + 0.3 * glass) * mix(1.0, waver, 0.6);
	vec3 colour = mix(m.lamp_color, m.lamp_color * vec3(1.0, 0.72, 0.42), smoothstep(0.9, 0.1, light));
	return colour * light * m.lamp_glow * 0.55 * (1.0 - 0.9 * lead);
}

MaterialSample model_material(HitSurface s, MaterialHeader header, ModelMaterial m) {
	MaterialSample o;
	vec2 size = vec2(textureSize(textures[nonuniformEXT(header.texture0)], 0));
	vec2 per_tile = size / m.tiles;
	vec4 atlas_rect = tile_rect(s, m.tiles);
	float max_level = log2(min(per_tile.x, per_tile.y));
	float level = clamp(log2(max(s.footprint * max(length(s.grad_u) * size.x, length(s.grad_v) * size.y), 0.0001)), 0.0, max_level);

	vec4 texel = sample_tile(header.texture0, s.uv, atlas_rect, level, size);
	vec4 relief = sample_tile(header.texture1, s.uv, atlas_rect, level, size);
	vec3 colour = texel.rgb * (1.0 + (relief.b - 0.5) * 2.0 * m.cavity);
	float grey = luminance(colour);
	vec3 albedo = mix(vec3(grey), colour, m.saturation) * m.value * m.albedo_color.rgb * s.tint.rgb;
	float ragged = position_hash(vec3(floor(s.uv * size * 0.25), 1.0)) * 0.25 + relief.b * 0.3;
	float dry = smoothstep(0.0, 1.0, s.extra.x * (0.8 + ragged));
	albedo = mix(mix(albedo, m.damp_colour * grey * 2.0, m.damp_stain) * (1.0 - m.foot_shade), albedo, dry);
	albedo *= 1.0 + (s.extra.y - 0.5) * 2.0 * m.facet_variation;
	vec3 position = floor(s.origin * 2.0) + s.seed * 0.37;
	if (s.variation > 0.0) {
		float tone = position_hash(position) - 0.5;
		float warmth = position_hash(position + 7.3) - 0.5;
		albedo *= (1.0 + tone * 2.0 * s.variation) * (1.0 + vec3(1.0, 0.1, -1.0) * warmth * s.variation);
		vec3 at = s.position / m.brush_size;
		float drift = blotch(at) * 0.65 + blotch(at * 2.3 + 11.0) * 0.35 - 0.5;
		albedo *= 1.0 + drift * 2.0 * s.variation;
	}
	o.albedo = albedo;

	vec2 slope = (relief.rg * 2.0 - 1.0) * m.relief * (1.0 - smoothstep(max_level - 3.0, max_level - 1.0, level));
	float longest = max(dot(s.grad_u, s.grad_u), dot(s.grad_v, s.grad_v));
	o.normal = longest > 0.0 ? normalize(s.normal + (s.grad_u * slope.x + s.grad_v * slope.y) * inversesqrt(longest)) : s.normal;

	float up = smoothstep(0.35, 0.95, s.geometric_normal.y);
	o.roughness = clamp(m.roughness - m.wet * up * (0.25 + 0.5 * relief.a) + (0.5 - relief.b) * 0.3, 0.05, 1.0);
	o.specular = m.specular;
	o.kind = SURFACE_CLASS(o.roughness);
	// What is much redder than green is bark or a stalk.
	float leaf = smoothstep(1.5, 1.2, albedo.r / max(albedo.g, 0.001));
	o.translucency = m.thin * leaf;
	// A tuft is lit as one with the grass that it stands in, and not blade by blade: seen from
	// the side its blades would be black on a light meadow.
	o.normal = normalize(mix(o.normal, vec3(0.0, 1.0, 0.0), 0.65 * leaf * smoothstep(0.0, 0.3, m.thin)));

	float lamp = sample_tile(header.texture2, s.uv, atlas_rect, level, size).r;
	float seed = position_hash(position + 3.1);
	float waver = 1.0 - m.lamp_flicker * (0.5 + 0.5 * sin(F.time * 9.0 + seed * 40.0) * sin(F.time * 13.7 + seed * 17.0));
	o.emission = m.lamp_color * lamp * m.lamp_glow * waver;
	if (m.room > 0.0 && lamp > 0.0) {
		vec3 pane_normal = s.geometric_normal;
		vec2 cell = (s.uv - atlas_rect.xy) / (atlas_rect.zw - atlas_rect.xy);
		float window = position_hash(floor(s.position * 0.9 + s.geometric_normal * 0.3) + floor(s.origin * 2.0));
		o.emission = room_light(s, atlas_rect, cell, window, waver, m, pane_normal) * lamp;
		o.normal = normalize(mix(o.normal, pane_normal, lamp));
		o.albedo *= 1.0 - 0.9 * lamp;
		o.roughness = mix(o.roughness, 0.12, lamp);
		o.specular = mix(o.specular, 0.5, lamp);
		o.kind = SURFACE_CLASS(o.roughness);
	}
	if (m.spirit_glow > 0.0 || m.spirit_eye_glow > 0.0) {
		o.emission += spirit_emission(to_srgb(colour), m);
	}
	return o;
}

// --- bouwdoos/landschap.gdshader and veld.gdshader ----------------------------

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
vec3 noise_slope(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	float a = cell_hash(i), b = cell_hash(i + vec2(1.0, 0.0)), c = cell_hash(i + vec2(0.0, 1.0)), d = cell_hash(i + vec2(1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y, du * (vec2(b - a, c - a) + k * u.yx));
}
float fbm(vec2 p) {
	float total = 0.0, amp = 0.5;
	for (int i = 0; i < 4; i++) {
		total += noise_slope(p).x * amp;
		p = TURN * p * 2.03 + vec2(17.1, 9.3);
		amp *= 0.5;
	}
	return total;
}
// Short grass near the camera. Every texel of the ground is a blade with a height of its own
// under the surface, and the ray goes down between them. Moves `at` to the blade that it meets
// and returns how high it meets it: 0 is the soil, 1 the tip of the tallest.
float turf(vec3 dir, vec3 normal, float depth, float lawn, inout vec2 at) {
	const int STEPS = 14;
	vec2 run = dir.xz / max(-dot(dir, normal), 0.1) * depth;
	float height = 1.0;
	for (int i = 0; i < STEPS; i++) {
		height = 1.0 - (float(i) + 0.5) / float(STEPS);
		vec2 cell = floor((at + run * (1.0 - height)) * TEXELS);
		float tuft = cell_hash(floor(cell / 5.0) + 17.0);
		if ((0.25 + 0.75 * cell_hash(cell + 5.0)) * (0.55 + 0.45 * tuft) * lawn >= height) {
			at = (cell + 0.5) / TEXELS;
			return height;
		}
	}
	at += run;
	return 0.0;
}
// Pebbles trodden into the soil: how much of one is here, and its slope.
vec3 pebble(vec2 at) {
	vec2 cell = floor(at), from = fract(at) - 0.5;
	float size = cell_hash(cell + 41.0) * 1.6 - 1.32;
	from -= (vec2(cell_hash(cell + 3.0), cell_hash(cell + 29.0)) - 0.5) * 0.4;
	float d = length(from * vec2(1.0, 1.35));
	return size <= 0.0 ? vec3(0.0) : vec3(smoothstep(0.0, 0.05, size * 0.75 - d), from / (size * 0.75));
}
MaterialSample land_material(HitSurface s, LandMaterial m, bool hills) {
	MaterialSample o;
	o.translucency = 0.0;
	float pixel = s.footprint;
	vec3 up = s.normal;
	vec2 flat_at = s.position.xz;
	if (hills && up.y < 0.82) {
		flat_at = abs(up.x) > abs(up.z) ? vec2(s.position.y * 1.25, s.position.z) : vec2(s.position.x, s.position.y * 1.25);
	}
	vec2 at = in_texels(flat_at, pixel);
	float near = 1.0 - smoothstep(0.08, 0.4, pixel);
	float close = 1.0 - smoothstep(0.02, 0.12, pixel);
	vec2 map = hills ? in_texels(s.position.xz, pixel) : at;
	float big = fbm(TURN * map * 0.055);
	float clumps = fbm(map * 0.42 + big * 2.0 + 3.7);
	vec3 dab = noise_slope(TURN * at * 1.9 + clumps * 1.5);
	vec3 fleck = noise_slope(TURN * TURN * at * vec2(6.5, 5.2));
	float mottle = (dab.x - 0.5) * near * 0.6 + (fleck.x - 0.5) * close * 0.4;

	vec3 col = mix(m.grass_shade, m.grass, smoothstep(0.22, 0.62, big + (clumps - 0.47) * m.patchiness + mottle * 0.12));
	col = mix(col, m.grass_light, smoothstep(0.42, 0.72, big * 0.45 + clumps * 0.6) * m.patchiness * 0.7);
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))) * vec3(1.08, 1.0, 0.8), 0.18);
	float dry = smoothstep(0.5, 0.78, clumps * 0.7 + (1.0 - big) * 0.35 + mottle * 0.15);
	col = mix(col, m.hay * 0.8, dry * m.hay_amount * 0.6);
	col *= 1.0 + mottle * 0.2;
	float blades = grain(TURN * at, pixel);
	col *= 1.0 + blades * m.grit * 2.2;
	// Tufts, for where a single blade is too small to see.
	float tufts = (fleck.x - 0.5) * close * 0.55 + (noise_slope(at * 19.0).x - 0.5) * (1.0 - smoothstep(0.015, 0.05, pixel)) * 0.5;
	col *= 1.0 + tufts;

	float sandy = 0.0, steep = 0.0, wave = 0.0;
	if (hills) {
		steep = smoothstep(0.93, 0.8, up.y);
		float tuft = smoothstep(0.62 - m.sand_green * 0.3, 0.7 - m.sand_green * 0.3, clumps + mottle * 0.1);
		sandy = clamp(s.tint.b * 1.5 - 0.25 + (clumps - 0.47) * 0.9 * (1.0 - s.tint.b), 0.0, 1.0);
		sandy = smoothstep(0.3, 0.6, sandy) * (1.0 - tuft * (1.0 - steep) * 0.85);
		vec2 wind = map * mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94));
		wave = wind.x * 11.0 + sin(wind.y * 1.3 + clumps * 5.0) * 1.4 + big * 9.0;
		float ripple = sin(wave) * near * (1.0 - steep) * m.ripples;
		vec3 beach = mix(m.sand_shade, m.sand, smoothstep(0.2, 0.55, big + (clumps - 0.47) * 0.5));
		beach = mix(beach, m.sand_light, smoothstep(0.45, 0.75, clumps) * 0.5);
		beach *= 1.0 + mottle * 0.16 + ripple * 0.09 + blades * m.grit * 1.2;
		col = mix(col, beach, sandy);
	}

	// Where a gust lays the grass flat it shows its pale side.
	float gust = wind_at(s.position.xz, F.time) / 10.0;
	col = mix(col, m.grass_light * 1.15, 0.45 * clamp(gust, 0.0, 1.0) * (0.6 + mottle) * (1.0 - sandy) * step(0.001, HOUR.wind));

	float ragged = (clumps - 0.47) * 1.1 + mottle * 0.16;
	float worn = smoothstep(0.3, 0.72, s.tint.r + ragged);
	float fringe = worn * (1.0 - worn) * 4.0;
	vec3 soil = mix(m.earth, m.mud, 0.15 + 0.4 * smoothstep(0.35, 0.65, dab.x * 0.4 + big * 0.6));
	soil = mix(soil, m.sand_shade * 0.95, sandy * 0.7);
	soil *= 1.0 + mottle * 0.22 + grain(at.yx, pixel) * m.grit * 1.6;
	vec3 stone = pebble(TURN * at * 6.5) * (1.0 - smoothstep(0.015, 0.05, pixel)) * (1.0 - sandy);
	soil = mix(soil, mix(soil, vec3(luminance(soil)), 0.4) * 1.2, stone.x);
	col = mix(col, soil, worn);
	col = mix(col, m.hay * 0.7, fringe * m.hay_amount * 0.35);

	float wet = smoothstep(0.25, 0.85, s.tint.g + ragged * 0.6);
	col = mix(col, mix(m.mud, m.grass_shade, 0.3) * (1.0 + mottle * 0.2), wet * 0.7);
	float below = smoothstep(0.0, 0.6, -s.position.y);
	col = mix(col, m.mud * (0.8 + 0.3 * clumps), below);
	wet = max(wet, below);

	vec2 slope = (dab.yz * TURN * 0.22 * near + (fleck.yz * vec2(1.0, 0.8)) * TURN * TURN * 0.2 * close) * m.relief;
	slope *= 1.0 - 0.5 * wet;
	slope += vec2(blades, grain(at + 3.7, pixel)) * m.relief * 0.35 * (1.0 - wet);
	slope *= 1.0 - 0.6 * sandy;
	slope -= stone.x * stone.yz * TURN * worn * 0.6;
	float lawn = (1.0 - worn) * (1.0 - sandy) * (1.0 - steep) * (1.0 - below) * (1.0 - 0.4 * wet), seen = texels_seen(pixel);
	if (lawn * seen > 0.02) {
		vec2 blade = flat_at;
		float tip = turf(s.ray_dir, s.normal, 0.22 * m.relief, lawn, blade);
		vec2 lean = vec2(cell_hash(floor(blade * TEXELS) + 71.0), cell_hash(floor(blade * TEXELS) + 83.0)) - 0.5;
		float part = seen * smoothstep(0.0, 0.3, lawn);
		col *= mix(1.0, (0.35 + 1.15 * min(tip / lawn, 1.0)) * (1.0 + lean.x * 0.25), part);
		slope += lean * part * 0.35;
	}
	slope += vec2(0.94, 0.34) * cos(wave) * 0.35 * near * (1.0 - steep) * m.ripples * sandy * (1.0 - worn);
	// Blown sand lies over all of it. It comes from bare sand and gets as far as the road.
	if (hills) {
		float blown = sand_over(s.position.xz, pixel) * clamp(sandy + worn * 0.7 + 0.15, 0.0, 1.0) * (1.0 - wet) * (1.0 - steep);
		col = mix(col, HOUR.sand_colour, blown);
		slope *= 1.0 - blown;
	}
	o.normal = normalize(s.normal - vec3(slope.x, 0.0, slope.y));
	o.albedo = col;
	float shine = max(wet * (0.75 + 0.25 * smoothstep(0.7, 0.3, dab.x)), (1.0 - sandy) * worn * 0.45 * smoothstep(0.6, 0.25, dab.x));
	o.roughness = mix(0.95, 0.35, shine * m.sheen);
	o.specular = mix(0.2, 0.35, shine * m.sheen);
	o.emission = vec3(0.0);
	o.kind = SURFACE_CLASS(o.roughness);
	return o;
}

// --- bouwdoos/keien.gdshader -------------------------------------------------

float from_edge(vec2 p, KeienMaterial m) {
	float d = min(p.x, m.width - p.x);
	return m.length_ > 0.0 ? min(d, min(p.y, m.length_ - p.y)) : d;
}
// The stone at a uv, and where in it that is.
struct Cobble {
	vec2 size, at;		// its size, and the place in it from -1 to 1 along each axis
	vec2 sway;
	float h, h2, h3;		// its random numbers
	float rim;			// 0 in the middle of the stone, 1 at its edge
	float body;			// 1 on the stone, 0 in the joint
	bool cutout;		// no stone lies here
};
Cobble cobble_at(vec2 uv, float pixel, KeienMaterial m) {
	Cobble c;
	float edge_in = from_edge(uv, m);
	bool rows = m.kerb > 0.0 && m.square_pattern < 0.5;
	bool in_kerb = rows && edge_in > m.margin && edge_in < m.margin + m.kerb;
	c.size = in_kerb ? vec2(0.75, m.kerb) : m.cobble;
	c.sway = vec2(value_noise(uv / m.cobble * 0.7), value_noise(uv / m.cobble * 0.7 + 31.0)) - 0.5;
	vec2 p = in_kerb ? vec2(uv.y, edge_in - m.margin) : uv + c.sway * m.cobble * 0.22;
	float shift = cell_hash(vec2(floor(p.y / c.size.y), 3.0));
	vec2 grid = vec2(p.x / c.size.x + shift, p.y / c.size.y);
	vec2 cell = floor(grid);
	c.h = cell_hash(cell + (in_kerb ? 71.0 : 0.0));
	c.h2 = cell_hash(cell + vec2(113.0, 57.0));
	c.h3 = cell_hash(cell + vec2(-219.0, 341.0));
	vec2 half_size = 0.5 - m.joint_width * (vec2(0.4) + 0.6 * vec2(c.h2, c.h3));
	c.at = (fract(grid) - 0.5) / half_size;
	float n = mix(9.0, 2.4, m.roundness);
	vec2 a = abs(c.at);
	c.rim = pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
	float soft = max(0.04, pixel);
	c.body = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, c.rim);
	if (rows && !in_kerb) {
		float cut = min(abs(edge_in - m.margin), abs(edge_in - m.margin - m.kerb)) / m.cobble.x;
		c.body *= smoothstep(0.0, 0.05 + soft, cut);
	}
	c.cutout = false;
	if (edge_in < m.margin) {
		vec2 middle = in_kerb ? uv : vec2((cell.x + 0.5 - shift) * c.size.x, (cell.y + 0.5) * c.size.y);
		float keep = (from_edge(middle, m) - 0.35 * min(c.size.x, c.size.y)) / m.margin;
		float mortar = smoothstep(0.35, 1.0, edge_in / m.margin + c.sway.x * 0.6);
		if (c.h2 > keep * 1.4) {
			c.body = 0.0;
		}
		c.cutout = max(c.body, mortar) < 0.5;
	}
	return c;
}
MaterialSample keien_material(HitSurface s, KeienMaterial m) {
	MaterialSample o;
	o.translucency = 0.0;
	float footprint = s.footprint * max(length(s.grad_u), length(s.grad_v));
	float pixel = footprint / min(m.cobble.x, m.cobble.y);
	float minified = smoothstep(0.25, 0.9, pixel);
	vec2 uv = in_texels(s.uv, footprint);
	Cobble c = cobble_at(uv, pixel, m);
	vec2 size = c.size, at = c.at, sway = c.sway, a = abs(c.at);
	float h = c.h, h2 = c.h2, h3 = c.h3, rim = c.rim, body = c.body;

	float wash = value_noise(uv / m.cobble * 0.13 + 7.0);
	vec3 col = mix(m.stone_shade, m.stone, 0.35 + 0.65 * smoothstep(0.0, 0.65, h));
	col = mix(col, m.stone_light, smoothstep(0.7, 1.0, h) * 0.6);
	col = mix(col, m.stone_warm, smoothstep(0.78, 0.9, h3) * 0.45);
	col *= 1.04 - 0.14 * rim * rim + 0.12 * (sway.x + sway.y);
	float wet = smoothstep(1.0 - m.damp - 0.25, 1.0 - m.damp + 0.25, wash * 0.7 + h2 * 0.3);
	vec2 turned = h3 > 0.5 ? uv : uv.yx;
	col *= 1.0 + grain(turned + h * 7.0, footprint) * m.grit * 2.0;
	col *= 1.0 - 0.22 * smoothstep(0.55, 1.0, rim) * (0.5 + cell_hash(floor(uv * TEXELS)));
	vec3 mortar_col = mix(m.joint, m.stone_shade * 0.55, 0.35) * (1.0 + grain(uv, footprint) * m.grit * 2.5);
	float mossy = smoothstep(1.0 - m.moss_amount, 1.0 - m.moss_amount * 0.6, value_noise(uv / m.cobble * 0.55 + 5.0) * 0.75 + h2 * 0.25);
	mortar_col = mix(mortar_col, m.moss * (1.0 + grain(uv.yx, footprint) * m.grit * 3.0), mossy);
	col = mix(col, m.moss, mossy * 0.25 * smoothstep(0.4, 1.0, rim));
	col = mix(mortar_col, col, body);
	vec3 average = mix(mix(m.stone_shade, m.stone, 0.8), mortar_col, 0.2);
	col = mix(col, average * (0.96 + 0.08 * wash), minified);
	col *= 1.0 - 0.18 * wet;

	float pool = smoothstep(1.0 - m.puddles - 0.12, 1.0 - m.puddles + 0.12, value_noise(uv / m.cobble * 0.21 + 13.0) * 0.8 + wash * 0.2);
	float crown = body * (1.0 - rim * rim) * (0.55 + 0.45 * h);
	float flood = clamp(pool * 1.7 - crown * 1.1, 0.0, 1.0) * (1.0 - minified * 0.5);
	col = mix(col, col * 0.42, flood);

	vec2 slope = sign(at) * pow(min(a, vec2(1.0)), vec2(3.4)) * min(size.x, size.y) / size * m.dome;
	slope += (vec2(h, h2) - 0.5) * 0.42 * m.dome;
	slope *= body * (1.0 - minified) * (1.0 - flood);
	o.normal = normalize(s.normal + normalize(s.grad_u + 0.00001) * slope.x + normalize(s.grad_v + 0.00001) * slope.y);
	o.albedo = col;
	float roughness = mix(0.74 + 0.1 * h3, 0.42 + 0.12 * h3, wet);
	o.roughness = mix(mix(mix(0.95, roughness, body), mix(0.85, 0.55, wet), minified), 0.07, flood);
	o.specular = mix(mix(0.15, 0.4, body), 0.6, flood);
	o.emission = vec3(0.0);
	o.kind = SURFACE_CLASS(o.roughness);
	return o;
}

// --- bouwdoos/water.gdshader and zee.gdshader --------------------------------

float wave_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float corner_height(vec2 corner, vec2 at, WaterMaterial m) {
	float speed = length(m.flow);
	vec2 dir = speed > 0.0001 ? m.flow / speed : vec2(0.0, 1.0);
	float k = TAU / (m.facet_size * 3.1);
	float swell = sin(dot(at, dir) * k - F.time * speed * k + wave_hash(corner) * 1.7);
	float bob = sin(F.time * 0.9 + wave_hash(corner + 17.0) * TAU);
	return m.wave_height * (0.6 * swell + 0.4 * bob);
}
// The normal of the water's facet at p (world x and z), and its height there.
vec3 facet(vec2 p, WaterMaterial m, out float height) {
	const float SKEW = 0.36602540378, UNSKEW = 0.2113248654;
	vec2 q = p / m.facet_size;
	vec2 cell = floor(q + (q.x + q.y) * SKEW);
	vec2 inner = q - (cell - (cell.x + cell.y) * UNSKEW);
	vec2 cb = cell + (inner.x > inner.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
	vec2 cc = cell + 1.0;
	vec2 wa = (cell - (cell.x + cell.y) * UNSKEW) * m.facet_size;
	vec2 wb = (cb - (cb.x + cb.y) * UNSKEW) * m.facet_size;
	vec2 wc = (cc - (cc.x + cc.y) * UNSKEW) * m.facet_size;
	vec3 a = vec3(wa.x, corner_height(cell, wa, m), wa.y);
	vec3 b = vec3(wb.x, corner_height(cb, wb, m), wb.y);
	vec3 c = vec3(wc.x, corner_height(cc, wc, m), wc.y);
	vec2 v0 = wb - wa, v1 = wc - wa, v2 = p - wa;
	float den = v0.x * v1.y - v1.x * v0.y;
	float u = (v2.x * v1.y - v1.x * v2.y) / den;
	float v = (v0.x * v2.y - v2.x * v0.y) / den;
	height = a.y + u * (b.y - a.y) + v * (c.y - a.y);
	vec3 n = normalize(cross(c - a, b - a));
	return n * sign(n.y);
}
MaterialSample water_material(HitSurface s, WaterMaterial m, bool sea) {
	MaterialSample o;
	o.translucency = 0.0;
	float height;
	vec3 n = facet(s.position.xz, m, height);
	float facets = s.footprint / m.facet_size;
	o.normal = normalize(mix(n, vec3(0.0, 1.0, 0.0), smoothstep(0.08, 0.35, facets)));
	o.albedo = m.deep;
	o.emission = vec3(0.0);
	o.roughness = 0.05;
	o.specular = 0.5;
	o.kind = SURFACE_WATER;
	if (sea) {
		float spread = smoothstep(0.02, 0.2, facets);
		o.roughness = mix(0.28, 0.46, spread);
		vec2 texel = floor(s.position.xz * 16.0) / 16.0;
		float speed = max(length(m.flow), 0.0001);
		vec2 dir = m.flow / speed;
		vec2 streak = vec2(dot(texel, dir) * 0.55 - F.time * speed * 0.55, dot(texel, vec2(-dir.y, dir.x)) * 0.13);
		vec2 cell = floor(streak);
		vec2 within = fract(streak);
		float lit = step(wave_hash(cell + 3.1), m.zeevonk_share);
		float torn = mix(wave_hash(floor(texel * 5.0) + 0.5), wave_hash(texel * 16.0 + 7.5), 0.62);
		float crest = smoothstep(0.25, 0.0, abs(within.x - 0.5 - 0.22 * sin(within.y * 6.28 + wave_hash(cell) * 6.28)))
				* smoothstep(0.0, 0.3, within.y) * smoothstep(1.0, 0.7, within.y);
		crest *= step(0.47, torn) * (0.4 + 0.6 * smoothstep(-0.3, 0.8, height / max(m.wave_height, 0.001)));
		o.emission = m.zeevonk * m.zeevonk_strength * lit * crest;
	}
	return o;
}

// --- a StandardMaterial3D ----------------------------------------------------

MaterialSample standard_material(HitSurface s, MaterialHeader header, StandardMaterial m) {
	MaterialSample o;
	o.translucency = 0.0;
	vec4 texel = m.albedo_color * mix(vec4(1.0), s.tint, m.vertex_colour);
	if (header.texture0 > 0u) {
		vec2 size = vec2(textureSize(textures[nonuniformEXT(header.texture0)], 0));
		float level = log2(max(s.footprint * max(length(s.grad_u) * size.x, length(s.grad_v) * size.y), 0.0001));
		texel *= textureLod(nonuniformEXT(sampler2D(textures[header.texture0], samplers[NEAREST_REPEAT])), s.uv, max(level, 0.0));
	}
	o.albedo = m.unshaded > 0.5 ? vec3(0.0) : texel.rgb;
	o.emission = m.emission * m.emission_energy_multiplier + (m.unshaded > 0.5 ? texel.rgb : vec3(0.0));
	o.normal = s.normal;
	o.roughness = m.roughness;
	o.specular = m.metallic_specular;
	o.kind = SURFACE_CLASS(o.roughness);
	return o;
}

// --- by kind -----------------------------------------------------------------

MaterialSample evaluate_material(HitSurface s) {
	uint64_t address = material_address(s.material);
	MaterialHeader header = ModelMaterialRef(address).header;
	switch (header.kind) {
		case MODEL: return model_material(s, header, ModelMaterialRef(address).params);
		case LAND: return land_material(s, LandMaterialRef(address).params, true);
		case VELD: return land_material(s, LandMaterialRef(address).params, false);
		case KEIEN: return keien_material(s, KeienMaterialRef(address).params);
		case STIL_WATER: return water_material(s, WaterMaterialRef(address).params, false);
		case ZEE: return water_material(s, WaterMaterialRef(address).params, true);
		default: return standard_material(s, header, StandardMaterialRef(address).params);
	}
}

// --- by kind, for a ray that carries light -----------------------------------

// The colour of a hit, and what it emits, for a ray that brings light and not a picture. It
// stands for a cone, so it takes the average of the material over what the cone meets:
// without grain, relief or blades of grass, which make up most of the work above.
struct LightSource { vec3 albedo, emission; };

LightSource model_light(HitSurface s, MaterialHeader header, ModelMaterial m) {
	LightSource o;
	vec2 size = vec2(textureSize(textures[nonuniformEXT(header.texture0)], 0));
	vec2 per_tile = size / m.tiles;
	vec4 atlas_rect = tile_rect(s, m.tiles);
	float level = clamp(log2(max(s.footprint * max(length(s.grad_u) * size.x, length(s.grad_v) * size.y), 0.0001)), 0.0, log2(min(per_tile.x, per_tile.y)));
	vec3 colour = sample_tile(header.texture0, s.uv, atlas_rect, level, size).rgb;
	float hollow = sample_tile(header.texture1, s.uv, atlas_rect, level, size).b;
	colour *= 1.0 + (hollow - 0.5) * 2.0 * m.cavity;
	float grey = luminance(colour);
	o.albedo = mix(vec3(grey), colour, m.saturation) * m.value * m.albedo_color.rgb * s.tint.rgb;
	float dry = smoothstep(0.0, 1.0, s.extra.x * (0.925 + hollow * 0.3));
	o.albedo = mix(mix(o.albedo, m.damp_colour * grey * 2.0, m.damp_stain) * (1.0 - m.foot_shade), o.albedo, dry);
	o.albedo *= 1.0 + (s.extra.y - 0.5) * 2.0 * m.facet_variation;
	vec3 position = floor(s.origin * 2.0) + s.seed * 0.37;
	if (s.variation > 0.0) {
		float tone = position_hash(position) - 0.5, warmth = position_hash(position + 7.3) - 0.5;
		o.albedo *= (1.0 + tone * 2.0 * s.variation) * (1.0 + vec3(1.0, 0.1, -1.0) * warmth * s.variation);
	}
	o.emission = vec3(0.0);
	if (m.lamp_glow > 0.0) {
		float lamp = sample_tile(header.texture2, s.uv, atlas_rect, level, size).r, seed = position_hash(position + 3.1);
		float waver = 1.0 - m.lamp_flicker * (0.5 + 0.5 * sin(F.time * 9.0 + seed * 40.0) * sin(F.time * 13.7 + seed * 17.0));
		o.emission = m.lamp_color * lamp * m.lamp_glow * waver;
		if (m.room > 0.0) {
			// The mean of `room_light` over a pane and all directions: how much light, and how
			// much of it has the colour of what is far from the candle.
			float window = position_hash(floor(s.position * 0.9 + s.geometric_normal * 0.3) + floor(s.origin * 2.0));
			float light = (0.5 + m.room * (0.02 + 0.06 * m.room)) * mix(0.45, 1.15, window) * mix(1.0, waver, 0.6);
			o.emission = m.lamp_color * mix(vec3(1.0), vec3(1.0, 0.72, 0.42), 0.55 * exp(-0.6 * m.room)) * light * m.lamp_glow * 0.55 * lamp;
			o.albedo *= 1.0 - 0.9 * lamp;
		}
	}
	if (m.spirit_glow > 0.0 || m.spirit_eye_glow > 0.0) {
		o.emission += spirit_emission(to_srgb(colour), m);
	}
	return o;
}
// `fbm` with only the first two of its octaves, and the mean of the others.
float broad_fbm(vec2 p) { return 0.5 * value_noise(p) + 0.25 * value_noise(TURN * p * 2.03 + vec2(17.1, 9.3)) + 0.09375; }
vec3 land_light(HitSurface s, LandMaterial m, bool hills) {
	float big = broad_fbm(TURN * s.position.xz * 0.055), clumps = broad_fbm(s.position.xz * 0.42 + big * 2.0 + 3.7);
	vec3 col = mix(m.grass_shade, m.grass, smoothstep(0.22, 0.62, big + (clumps - 0.47) * m.patchiness));
	col = mix(col, m.grass_light, smoothstep(0.42, 0.72, big * 0.45 + clumps * 0.6) * m.patchiness * 0.7);
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))) * vec3(1.08, 1.0, 0.8), 0.18);
	col = mix(col, m.hay * 0.8, smoothstep(0.5, 0.78, clumps * 0.7 + (1.0 - big) * 0.35) * m.hay_amount * 0.6);
	float sandy = 0.0;
	if (hills) {
		float steep = smoothstep(0.93, 0.8, s.normal.y);
		float tuft = smoothstep(0.62 - m.sand_green * 0.3, 0.7 - m.sand_green * 0.3, clumps);
		sandy = clamp(s.tint.b * 1.5 - 0.25 + (clumps - 0.47) * 0.9 * (1.0 - s.tint.b), 0.0, 1.0);
		sandy = smoothstep(0.3, 0.6, sandy) * (1.0 - tuft * (1.0 - steep) * 0.85);
		vec3 beach = mix(m.sand_shade, m.sand, smoothstep(0.2, 0.55, big + (clumps - 0.47) * 0.5));
		col = mix(col, mix(beach, m.sand_light, smoothstep(0.45, 0.75, clumps) * 0.5), sandy);
	}
	col = mix(col, m.grass_light * 1.15, 0.27 * clamp(HOUR.wind / 10.0, 0.0, 1.0) * (1.0 - sandy));
	float ragged = (clumps - 0.47) * 1.1, worn = smoothstep(0.3, 0.72, s.tint.r + ragged);
	vec3 soil = mix(m.earth, m.mud, 0.15 + 0.4 * smoothstep(0.35, 0.65, 0.2 + big * 0.6));
	col = mix(col, mix(soil, m.sand_shade * 0.95, sandy * 0.7), worn);
	col = mix(col, m.hay * 0.7, worn * (1.0 - worn) * 4.0 * m.hay_amount * 0.35);
	col = mix(col, mix(m.mud, m.grass_shade, 0.3), smoothstep(0.25, 0.85, s.tint.g + ragged * 0.6) * 0.7);
	return mix(col, m.mud * (0.8 + 0.3 * clumps), smoothstep(0.0, 0.6, -s.position.y));
}
vec3 keien_light(HitSurface s, KeienMaterial m) {
	float wash = value_noise(s.uv / m.cobble * 0.13 + 7.0);
	vec3 col = mix(mix(m.stone_shade, m.stone, 0.8), mix(mix(m.joint, m.stone_shade * 0.55, 0.35), m.moss, m.moss_amount * 0.5), 0.2) * (0.96 + 0.08 * wash);
	float wet = smoothstep(1.0 - m.damp - 0.25, 1.0 - m.damp + 0.25, wash * 0.7 + 0.15);
	float pool = smoothstep(1.0 - m.puddles - 0.12, 1.0 - m.puddles + 0.12, value_noise(s.uv / m.cobble * 0.21 + 13.0) * 0.8 + wash * 0.2);
	return col * (1.0 - 0.18 * wet) * mix(1.0, 0.42, clamp(pool * 1.7 - 0.4, 0.0, 1.0) * 0.5);
}
LightSource evaluate_light(HitSurface s) {
	uint64_t address = material_address(s.material);
	MaterialHeader header = ModelMaterialRef(address).header;
	switch (header.kind) {
		case MODEL: return model_light(s, header, ModelMaterialRef(address).params);
		case LAND: return LightSource(land_light(s, LandMaterialRef(address).params, true), vec3(0.0));
		case VELD: return LightSource(land_light(s, LandMaterialRef(address).params, false), vec3(0.0));
		case KEIEN: return LightSource(keien_light(s, KeienMaterialRef(address).params), vec3(0.0));
		case STIL_WATER: case ZEE: return LightSource(WaterMaterialRef(address).params.deep, vec3(0.0));
		default: MaterialSample o = standard_material(s, header, StandardMaterialRef(address).params); return LightSource(o.albedo, o.emission);
	}
}
// The alpha test: true where the material is cut out.
bool is_cutout(HitSurface s) {
	uint64_t address = material_address(s.material);
	MaterialHeader header = ModelMaterialRef(address).header;
	bool cutout = false;
	if (header.kind == MODEL) {
		ModelMaterial m = ModelMaterialRef(address).params;
		vec2 size = vec2(textureSize(textures[nonuniformEXT(header.texture0)], 0));
		cutout = sample_tile(header.texture0, s.uv, tile_rect(s, m.tiles), 0.0, size).a * m.albedo_color.a * s.tint.a < m.alpha_scissor;
	} else if (header.kind == STANDARD && header.texture0 > 0u) {
		StandardMaterial m = StandardMaterialRef(address).params;
		cutout = textureLod(nonuniformEXT(sampler2D(textures[header.texture0], samplers[NEAREST_REPEAT])), s.uv, 0.0).a * m.albedo_color.a
				< max(m.alpha_scissor_threshold, 0.01);
	}
	return cutout;
}

// --- transparent materials ---------------------------------------------------

// A transparent layer, with premultiplied alpha: it hides `opacity` of what is behind it
// and adds `light`.
struct TransparentSample {
	vec3 light;
	float opacity;
	float priority;		// the order at equal distance
	bool no_depth_test;		// it shows through what is in front of it
	float fade_distance;	// soft particles: metres over which it fades near a surface
	bool lit;			// it shows only the light that falls on it
	bool is_text;		// like letters on a board: it gets motion vectors
};
TransparentSample evaluate_transparent(HitSurface s, bool front) {
	uint64_t address = material_address(s.material);
	MaterialHeader header = ModelMaterialRef(address).header;
	TransparentSample v = TransparentSample(vec3(0.0), 0.0, 0.0, false, 0.0, false, false);
	if (header.kind == STANDARD) {
		StandardMaterial m = StandardMaterialRef(address).params;
		if (!front && m.two_sided < 0.5) {
			return v;
		}
		vec4 tint = m.srgb_tint > 0.5 ? vec4(to_linear(s.tint.rgb), s.tint.a) : s.tint;
		vec4 texel = m.albedo_color * mix(vec4(1.0), tint, m.vertex_colour);
		if (header.texture0 > 0u) {
			vec2 size = vec2(textureSize(textures[nonuniformEXT(header.texture0)], 0));
			float level = max(log2(max(s.footprint * max(length(s.grad_u) * size.x, length(s.grad_v) * size.y), 0.0001)), 0.0);
			texel *= m.smooth_ > 0.5 ? textureLod(nonuniformEXT(sampler2D(textures[header.texture0], samplers[LINEAR_REPEAT])), s.uv, level)
					: textureLod(nonuniformEXT(sampler2D(textures[header.texture0], samplers[NEAREST_REPEAT])), s.uv, level);
		}
		v.light = (texel.rgb + m.emission * m.emission_energy_multiplier) * texel.a;
		v.opacity = m.added > 0.5 ? 0.0 : texel.a;
		v.priority = m.priority;
		v.no_depth_test = m.over_all > 0.5;
		v.fade_distance = m.fade_near;
		v.lit = m.unshaded < 0.5;
		v.is_text = m.added < 0.5 && texel.a > 0.5;
		return v;
	}
	if (header.kind == STER || header.kind == STREEP) {
		vec2 p = s.uv * 2.0 - 1.0;
		if (header.kind == STREEP) {
			p = abs(p);
			v.opacity = clamp((1.0 - p.x * p.x) * (1.0 - p.y * p.y * p.y), 0.0, 1.0) * s.tint.a;
			v.light = s.tint.rgb * v.opacity;
			return v;
		}
		SterMaterial m = SterMaterialRef(address).params;
		float d = length(p);
		float rays = max(exp(-abs(p.x) * m.sharpness) * (1.0 - abs(p.y)), exp(-abs(p.y) * m.sharpness) * (1.0 - abs(p.x)));
		float emission = (rays + m.core * exp(-d * d * 10.0)) * (1.0 - smoothstep(0.85, 1.0, d));
		v.light = s.tint.rgb * clamp(emission, 0.0, 1.0) * s.tint.a;
		return v;
	}
	// A mote: a small core in a wide faint halo; a wisp is all halo.
	float dot_shape = max(1.0 - length(s.uv - 0.5) * 2.0, 0.0);
	float body = s.variation > 1.5 ? dot_shape * dot_shape * dot_shape : dot_shape * dot_shape * 0.35 + smoothstep(0.55, 1.0, dot_shape);
	v.light = s.tint.rgb * clamp(body * s.tint.a, 0.0, 1.0);
	v.lit = s.variation < 0.5;
	return v;
}
