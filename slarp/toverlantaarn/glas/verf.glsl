// The paints: what a surface looks like at a place, for a pixel and for a ray alike.
// They are the shaders of sfeer/ and bouwdoos/ that Godot shows in the editor. Keep
// the two alike where they paint the same.
#include "gemeen.glsl"
#include "weer.glsl"

const uint VERF = 0u, LAND = 1u, VELD = 2u, KEIEN = 3u, STIL_WATER = 4u, ZEE = 5u, VLAK = 6u, STER = 7u, STREEP = 8u, MOTE = 9u;
const uint HOLES = 1u;

layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Verf_at { Head head; Verf it; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Land_at { Head head; Land it; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Keien_at { Head head; Keien it; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Water_at { Head head; Water it; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Vlak_at { Head head; Vlak it; };
layout(buffer_reference, scalar, buffer_reference_align = 4) readonly buffer Ster_at { Head head; Ster it; };
const int PAINT_ROOM = 256;
uint64_t paint_at(uint n) { return F.paints + uint64_t(n * PAINT_ROOM); }

// Where a ray met a triangle.
struct Spot {
	vec3 place;
	vec3 at_home;		// the place in the space of the thing
	vec3 flat_normal;	// of the triangle, towards the eye
	vec3 normal;		// as the corners have it, towards the eye
	vec2 uv;
	vec2 extra;		// how high above the foot, and a number for its facet
	vec4 rect;		// its rectangle in the atlas
	vec4 tint;
	vec3 across;		// how u and v run through the world: their slope, in 1/m
	vec3 along;
	float metres;		// what one pixel takes of it
	vec3 origin;		// of the thing
	float variation;
	float seed;
	uint paint;
};
struct Look {
	vec3 albedo;
	vec3 normal;
	vec3 glow;
	float rough;
	float specular;
	uint kind;
	float thin;		// how much light shines through from behind
};

// What is this smooth shows an image of the world around it: it gets rays for it.
#define WET_BELOW(rough) ((rough) < 0.75 ? WET : PAINTED)

// --- paint in texels: sfeer/korrel.gdshaderinc -------------------------------

const float TEXELS = 64.0;
float texels_seen(float metres) { return 1.0 - smoothstep(0.6, 1.4, metres * TEXELS); }
vec2 in_texels(vec2 at, float metres) { return mix(at, (floor(at * TEXELS) + 0.5) / TEXELS, texels_seen(metres)); }
float grain(vec2 at, float metres) {
	float seen = texels_seen(metres);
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
float place_hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float blotch(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(place_hash(i), place_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				mix(place_hash(i + vec3(0.0, 1.0, 0.0)), place_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(place_hash(i + vec3(0.0, 0.0, 1.0)), place_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				mix(place_hash(i + vec3(0.0, 1.0, 1.0)), place_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
vec3 spirit_emission(vec3 c, Verf m) {
	float top = max(m.spirit_eye_glow, m.spirit_glow);
	float rest = m.spirit_glow / top;
	float cyan = clamp((min(c.g, c.b) - c.r - 0.12) / 0.2, 0.0, 1.0) * clamp((max(c.g, c.b) - 0.4) / 0.25, 0.0, 1.0);
	float grey = 1.0 - clamp((highest(c) - min(c.r, min(c.g, c.b))) * 2.5, 0.0, 1.0);
	vec3 inner = to_srgb(m.spirit_light) * ((0.35 + bright(c)) * grey * rest);
	vec3 body = clamp(inner + c * (rest * (1.0 - grey) * 0.5), 0.0, 1.0);
	return to_linear(mix(body, c, cyan)) * top;
}
vec4 in_tile(uint picture, vec2 uv, vec4 rect, float level, vec2 size) {
	vec2 margin = min(0.5 * exp2(ceil(level)) / size, (rect.zw - rect.xy) * 0.5);
	return textureLod(nonuniformEXT(sampler2D(pictures[picture], samplers[NEAREST])), clamp(uv, rect.xy + margin, rect.zw - margin), level);
}
vec4 tile_of(Spot s, vec2 tiles) {
	if (s.rect.z <= s.rect.x || s.rect.w <= s.rect.y) {
		vec2 low = floor(s.uv * tiles) / tiles;
		return vec4(low, low + 1.0 / tiles);
	}
	return s.rect;
}
Look verf(Spot s, Head head, Verf m) {
	Look o;
	vec2 size = vec2(textureSize(pictures[nonuniformEXT(head.first)], 0));
	vec2 per_tile = size / m.tiles;
	vec4 rect = tile_of(s, m.tiles);
	float top = log2(min(per_tile.x, per_tile.y));
	float seen = clamp(log2(max(s.metres * max(length(s.across) * size.x, length(s.along) * size.y), 0.0001)), 0.0, top);

	vec4 paint = in_tile(head.first, s.uv, rect, seen, size);
	vec4 shape = in_tile(head.second, s.uv, rect, seen, size);
	vec3 colour = paint.rgb * (1.0 + (shape.b - 0.5) * 2.0 * m.cavity);
	float grey = bright(colour);
	vec3 albedo = mix(vec3(grey), colour, m.saturation) * m.value * m.albedo_color.rgb * s.tint.rgb;
	float ragged = place_hash(vec3(floor(s.uv * size * 0.25), 1.0)) * 0.25 + shape.b * 0.3;
	float dry = smoothstep(0.0, 1.0, s.extra.x * (0.8 + ragged));
	albedo = mix(mix(albedo, m.damp_colour * grey * 2.0, m.damp_stain) * (1.0 - m.foot_shade), albedo, dry);
	albedo *= 1.0 + (s.extra.y - 0.5) * 2.0 * m.facet_variation;
	vec3 place = floor(s.origin * 2.0) + s.seed * 0.37;
	if (s.variation > 0.0) {
		float tone = place_hash(place) - 0.5;
		float warmth = place_hash(place + 7.3) - 0.5;
		albedo *= (1.0 + tone * 2.0 * s.variation) * (1.0 + vec3(1.0, 0.1, -1.0) * warmth * s.variation);
		vec3 at = s.place / m.brush_size;
		float drift = blotch(at) * 0.65 + blotch(at * 2.3 + 11.0) * 0.35 - 0.5;
		albedo *= 1.0 + drift * 2.0 * s.variation;
	}
	o.albedo = albedo;

	vec2 slope = (shape.rg * 2.0 - 1.0) * m.relief * (1.0 - smoothstep(top - 3.0, top - 1.0, seen));
	float longest = max(dot(s.across, s.across), dot(s.along, s.along));
	o.normal = longest > 0.0 ? normalize(s.normal + (s.across * slope.x + s.along * slope.y) * inversesqrt(longest)) : s.normal;

	float up = smoothstep(0.35, 0.95, s.flat_normal.y);
	o.rough = clamp(m.roughness - m.wet * up * (0.25 + 0.5 * shape.a) + (0.5 - shape.b) * 0.3, 0.05, 1.0);
	o.specular = m.specular;
	o.kind = WET_BELOW(o.rough);
	// What is much redder than green is bark or a stalk.
	o.thin = m.thin * smoothstep(1.5, 1.2, albedo.r / max(albedo.g, 0.001));

	float lamp = in_tile(head.third, s.uv, rect, seen, size).r;
	float seed = place_hash(place + 3.1);
	float waver = 1.0 - m.lamp_flicker * (0.5 + 0.5 * sin(F.time * 9.0 + seed * 40.0) * sin(F.time * 13.7 + seed * 17.0));
	o.glow = m.lamp_color * lamp * m.lamp_glow * waver;
	if (m.spirit_glow > 0.0 || m.spirit_eye_glow > 0.0) {
		o.glow += spirit_emission(to_srgb(colour), m);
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
Look land(Spot s, Land m, bool hills) {
	Look o;
	o.thin = 0.0;
	float pixel = s.metres;
	vec3 up = s.normal;
	vec2 flat_at = s.place.xz;
	if (hills && up.y < 0.82) {
		flat_at = abs(up.x) > abs(up.z) ? vec2(s.place.y * 1.25, s.place.z) : vec2(s.place.x, s.place.y * 1.25);
	}
	vec2 at = in_texels(flat_at, pixel);
	float near = 1.0 - smoothstep(0.08, 0.4, pixel);
	float close = 1.0 - smoothstep(0.02, 0.12, pixel);
	vec2 map = hills ? in_texels(s.place.xz, pixel) : at;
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
	float gust = wind_at(s.place.xz, F.time) / 10.0;
	col = mix(col, m.grass_light * 1.15, 0.45 * clamp(gust, 0.0, 1.0) * (0.6 + mottle) * (1.0 - sandy) * step(0.001, HOUR.wind));

	float ragged = (clumps - 0.47) * 1.1 + mottle * 0.16;
	float worn = smoothstep(0.3, 0.72, s.tint.r + ragged);
	float fringe = worn * (1.0 - worn) * 4.0;
	vec3 soil = mix(m.earth, m.mud, 0.15 + 0.4 * smoothstep(0.35, 0.65, dab.x * 0.4 + big * 0.6));
	soil = mix(soil, m.sand_shade * 0.95, sandy * 0.7);
	soil *= 1.0 + mottle * 0.22 + grain(at.yx, pixel) * m.grit * 1.6;
	col = mix(col, soil, worn);
	col = mix(col, m.hay * 0.7, fringe * m.hay_amount * 0.35);

	float wet = smoothstep(0.25, 0.85, s.tint.g + ragged * 0.6);
	col = mix(col, mix(m.mud, m.grass_shade, 0.3) * (1.0 + mottle * 0.2), wet * 0.7);
	float below = smoothstep(0.0, 0.6, -s.place.y);
	col = mix(col, m.mud * (0.8 + 0.3 * clumps), below);
	wet = max(wet, below);

	vec2 slope = (dab.yz * TURN * 0.22 * near + (fleck.yz * vec2(1.0, 0.8)) * TURN * TURN * 0.2 * close) * m.relief;
	slope *= 1.0 - 0.5 * wet;
	slope += vec2(blades, grain(at + 3.7, pixel)) * m.relief * 0.35 * (1.0 - wet);
	slope *= 1.0 - 0.6 * sandy;
	slope += vec2(0.94, 0.34) * cos(wave) * 0.35 * near * (1.0 - steep) * m.ripples * sandy * (1.0 - worn);
	// Blown sand lies over all of it. It comes from bare sand and gets as far as the road.
	if (hills) {
		float blown = sand_over(s.place.xz, pixel) * clamp(sandy + worn * 0.7 + 0.15, 0.0, 1.0) * (1.0 - wet) * (1.0 - steep);
		col = mix(col, HOUR.sand_colour, blown);
		slope *= 1.0 - blown;
	}
	o.normal = normalize(s.normal - vec3(slope.x, 0.0, slope.y));
	o.albedo = col;
	float shine = max(wet * (0.75 + 0.25 * smoothstep(0.7, 0.3, dab.x)), (1.0 - sandy) * worn * 0.45 * smoothstep(0.6, 0.25, dab.x));
	o.rough = mix(0.95, 0.35, shine * m.sheen);
	o.specular = mix(0.2, 0.35, shine * m.sheen);
	o.glow = vec3(0.0);
	o.kind = WET_BELOW(o.rough);
	return o;
}

// --- bouwdoos/keien.gdshader -------------------------------------------------

float from_edge(vec2 p, Keien m) {
	float d = min(p.x, m.width - p.x);
	return m.length_ > 0.0 ? min(d, min(p.y, m.length_ - p.y)) : d;
}
// `hole` says that no stone lies here.
Look keien(Spot s, Keien m, out bool hole) {
	Look o;
	o.thin = 0.0;
	hole = false;
	float metres = s.metres * max(length(s.across), length(s.along));
	float pixel = metres / min(m.cobble.x, m.cobble.y);
	float far = smoothstep(0.25, 0.9, pixel);
	vec2 uv = in_texels(s.uv, metres);

	float edge_in = from_edge(uv, m);
	bool rows = m.kerb > 0.0 && m.square_pattern < 0.5;
	bool in_kerb = rows && edge_in > m.margin && edge_in < m.margin + m.kerb;
	vec2 size = in_kerb ? vec2(0.75, m.kerb) : m.cobble;
	vec2 sway = vec2(soft_noise(uv / m.cobble * 0.7), soft_noise(uv / m.cobble * 0.7 + 31.0)) - 0.5;
	vec2 p = in_kerb ? vec2(uv.y, edge_in - m.margin) : uv + sway * m.cobble * 0.22;
	float shift = cell_hash(vec2(floor(p.y / size.y), 3.0));
	vec2 grid = vec2(p.x / size.x + shift, p.y / size.y);
	vec2 cell = floor(grid);
	float h = cell_hash(cell + (in_kerb ? 71.0 : 0.0));
	float h2 = cell_hash(cell + vec2(113.0, 57.0));
	float h3 = cell_hash(cell + vec2(-219.0, 341.0));

	vec2 half_size = 0.5 - m.joint_width * (vec2(0.4) + 0.6 * vec2(h2, h3));
	vec2 at = (fract(grid) - 0.5) / half_size;
	float n = mix(9.0, 2.4, m.roundness);
	vec2 a = abs(at);
	float rim = pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
	float soft = max(0.04, pixel);
	float body = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, rim);
	if (rows && !in_kerb) {
		float cut = min(abs(edge_in - m.margin), abs(edge_in - m.margin - m.kerb)) / m.cobble.x;
		body *= smoothstep(0.0, 0.05 + soft, cut);
	}
	if (edge_in < m.margin) {
		vec2 middle = in_kerb ? uv : vec2((cell.x + 0.5 - shift) * size.x, (cell.y + 0.5) * size.y);
		float keep = (from_edge(middle, m) - 0.35 * min(size.x, size.y)) / m.margin;
		float mortar = smoothstep(0.35, 1.0, edge_in / m.margin + sway.x * 0.6);
		if (h2 > keep * 1.4) {
			body = 0.0;
		}
		hole = max(body, mortar) < 0.5;
	}

	float wash = soft_noise(uv / m.cobble * 0.13 + 7.0);
	vec3 col = mix(m.stone_shade, m.stone, 0.35 + 0.65 * smoothstep(0.0, 0.65, h));
	col = mix(col, m.stone_light, smoothstep(0.7, 1.0, h) * 0.6);
	col = mix(col, m.stone_warm, smoothstep(0.78, 0.9, h3) * 0.45);
	col *= 1.04 - 0.14 * rim * rim + 0.12 * (sway.x + sway.y);
	float wet = smoothstep(1.0 - m.damp - 0.25, 1.0 - m.damp + 0.25, wash * 0.7 + h2 * 0.3);
	vec2 turned = h3 > 0.5 ? uv : uv.yx;
	col *= 1.0 + grain(turned + h * 7.0, metres) * m.grit * 2.0;
	col *= 1.0 - 0.22 * smoothstep(0.55, 1.0, rim) * (0.5 + cell_hash(floor(uv * TEXELS)));
	vec3 mortar_col = mix(m.joint, m.stone_shade * 0.55, 0.35) * (1.0 + grain(uv, metres) * m.grit * 2.5);
	float mossy = smoothstep(1.0 - m.moss_amount, 1.0 - m.moss_amount * 0.6, soft_noise(uv / m.cobble * 0.55 + 5.0) * 0.75 + h2 * 0.25);
	mortar_col = mix(mortar_col, m.moss * (1.0 + grain(uv.yx, metres) * m.grit * 3.0), mossy);
	col = mix(col, m.moss, mossy * 0.25 * smoothstep(0.4, 1.0, rim));
	col = mix(mortar_col, col, body);
	vec3 average = mix(mix(m.stone_shade, m.stone, 0.8), mortar_col, 0.2);
	col = mix(col, average * (0.96 + 0.08 * wash), far);
	col *= 1.0 - 0.18 * wet;

	float pool = smoothstep(1.0 - m.puddles - 0.12, 1.0 - m.puddles + 0.12, soft_noise(uv / m.cobble * 0.21 + 13.0) * 0.8 + wash * 0.2);
	float crown = body * (1.0 - rim * rim) * (0.55 + 0.45 * h);
	float flood = clamp(pool * 1.7 - crown * 1.1, 0.0, 1.0) * (1.0 - far * 0.5);
	col = mix(col, col * 0.42, flood);

	vec2 slope = sign(at) * pow(min(a, vec2(1.0)), vec2(3.4)) * min(size.x, size.y) / size * m.dome;
	slope += (vec2(h, h2) - 0.5) * 0.42 * m.dome;
	slope *= body * (1.0 - far) * (1.0 - flood);
	o.normal = normalize(s.normal + normalize(s.across + 0.00001) * slope.x + normalize(s.along + 0.00001) * slope.y);
	o.albedo = col;
	float rough = mix(0.74 + 0.1 * h3, 0.42 + 0.12 * h3, wet);
	o.rough = mix(mix(mix(0.95, rough, body), mix(0.85, 0.55, wet), far), 0.07, flood);
	o.specular = mix(mix(0.15, 0.4, body), 0.6, flood);
	o.glow = vec3(0.0);
	o.kind = WET_BELOW(o.rough);
	return o;
}

// --- bouwdoos/water.gdshader and zee.gdshader --------------------------------

float wave_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float corner_height(vec2 corner, vec2 at, Water m) {
	float speed = length(m.flow);
	vec2 dir = speed > 0.0001 ? m.flow / speed : vec2(0.0, 1.0);
	float k = TAU / (m.facet_size * 3.1);
	float swell = sin(dot(at, dir) * k - F.time * speed * k + wave_hash(corner) * 1.7);
	float bob = sin(F.time * 0.9 + wave_hash(corner + 17.0) * TAU);
	return m.wave_height * (0.6 * swell + 0.4 * bob);
}
// The normal of the water's facet at p (world x and z), and its height there.
vec3 facet(vec2 p, Water m, out float height) {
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
Look water(Spot s, Water m, bool sea) {
	Look o;
	o.thin = 0.0;
	float height;
	vec3 n = facet(s.place.xz, m, height);
	float facets = s.metres / m.facet_size;
	o.normal = normalize(mix(n, vec3(0.0, 1.0, 0.0), smoothstep(0.08, 0.35, facets)));
	o.albedo = m.deep;
	o.glow = vec3(0.0);
	o.rough = 0.05;
	o.specular = 0.5;
	o.kind = WATER;
	if (sea) {
		float spread = smoothstep(0.02, 0.2, facets);
		o.rough = mix(0.28, 0.46, spread);
		vec2 texel = floor(s.place.xz * 16.0) / 16.0;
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
		o.glow = m.zeevonk * m.zeevonk_strength * lit * crest;
	}
	return o;
}

// --- a StandardMaterial3D ----------------------------------------------------

Look vlak(Spot s, Head head, Vlak m) {
	Look o;
	o.thin = 0.0;
	vec4 paint = m.albedo_color * mix(vec4(1.0), s.tint, m.vertex_colour);
	if (head.first > 0u) {
		vec2 size = vec2(textureSize(pictures[nonuniformEXT(head.first)], 0));
		float level = log2(max(s.metres * max(length(s.across) * size.x, length(s.along) * size.y), 0.0001));
		paint *= textureLod(nonuniformEXT(sampler2D(pictures[head.first], samplers[NEAREST_AROUND])), s.uv, max(level, 0.0));
	}
	o.albedo = m.unshaded > 0.5 ? vec3(0.0) : paint.rgb;
	o.glow = m.emission * m.emission_energy_multiplier + (m.unshaded > 0.5 ? paint.rgb : vec3(0.0));
	o.normal = s.normal;
	o.rough = m.roughness;
	o.specular = m.metallic_specular;
	o.kind = WET_BELOW(o.rough);
	return o;
}

// --- which one ---------------------------------------------------------------

Look look_of(Spot s) {
	uint64_t at = paint_at(s.paint);
	Head head = Verf_at(at).head;
	bool hole;
	switch (head.kind) {
		case VERF: return verf(s, head, Verf_at(at).it);
		case LAND: return land(s, Land_at(at).it, true);
		case VELD: return land(s, Land_at(at).it, false);
		case KEIEN: return keien(s, Keien_at(at).it, hole);
		case STIL_WATER: return water(s, Water_at(at).it, false);
		case ZEE: return water(s, Water_at(at).it, true);
		default: return vlak(s, head, Vlak_at(at).it);
	}
}
// Does a ray pass through a hole in the paint here?
bool open_at(Spot s) {
	uint64_t at = paint_at(s.paint);
	Head head = Verf_at(at).head;
	bool hole = false;
	if (head.kind == VERF) {
		Verf m = Verf_at(at).it;
		vec2 size = vec2(textureSize(pictures[nonuniformEXT(head.first)], 0));
		hole = in_tile(head.first, s.uv, tile_of(s, m.tiles), 0.0, size).a * m.albedo_color.a * s.tint.a < m.alpha_scissor;
	} else if (head.kind == VLAK && head.first > 0u) {
		Vlak m = Vlak_at(at).it;
		hole = textureLod(nonuniformEXT(sampler2D(pictures[head.first], samplers[NEAREST_AROUND])), s.uv, 0.0).a * m.albedo_color.a
				< max(m.alpha_scissor_threshold, 0.01);
	}
	return hole;
}

// --- what lets light through -------------------------------------------------

// What a veil does with what is behind it: it hides `cover` of it and adds `light`.
struct Veil {
	vec3 light;
	float cover;
	float priority;		// which goes over which at the same distance
	bool over_all;		// it shows through what stands before it
	float fade_near;	// metres over which it fades where it touches something
	bool lit;			// it shows only the light that falls on it
	bool writing;		// it stays in its place, like letters on a board
};
Veil veil_of(Spot s, bool front) {
	uint64_t at = paint_at(s.paint);
	Head head = Verf_at(at).head;
	Veil v = Veil(vec3(0.0), 0.0, 0.0, false, 0.0, false, false);
	if (head.kind == VLAK) {
		Vlak m = Vlak_at(at).it;
		if (!front && m.two_sided < 0.5) {
			return v;
		}
		vec4 tint = m.srgb_tint > 0.5 ? vec4(to_linear(s.tint.rgb), s.tint.a) : s.tint;
		vec4 paint = m.albedo_color * mix(vec4(1.0), tint, m.vertex_colour);
		if (head.first > 0u) {
			vec2 size = vec2(textureSize(pictures[nonuniformEXT(head.first)], 0));
			float level = max(log2(max(s.metres * max(length(s.across) * size.x, length(s.along) * size.y), 0.0001)), 0.0);
			paint *= m.smooth_ > 0.5 ? textureLod(nonuniformEXT(sampler2D(pictures[head.first], samplers[SMOOTH_AROUND])), s.uv, level)
					: textureLod(nonuniformEXT(sampler2D(pictures[head.first], samplers[NEAREST_AROUND])), s.uv, level);
		}
		v.light = (paint.rgb + m.emission * m.emission_energy_multiplier) * paint.a;
		v.cover = m.added > 0.5 ? 0.0 : paint.a;
		v.priority = m.priority;
		v.over_all = m.over_all > 0.5;
		v.fade_near = m.fade_near;
		v.lit = m.unshaded < 0.5;
		v.writing = m.added < 0.5 && paint.a > 0.5;
		return v;
	}
	if (head.kind == STER || head.kind == STREEP) {
		vec2 p = s.uv * 2.0 - 1.0;
		if (head.kind == STREEP) {
			p = abs(p);
			v.cover = clamp((1.0 - p.x * p.x) * (1.0 - p.y * p.y * p.y), 0.0, 1.0) * s.tint.a;
			v.light = s.tint.rgb * v.cover;
			return v;
		}
		Ster m = Ster_at(at).it;
		float d = length(p);
		float rays = max(exp(-abs(p.x) * m.sharpness) * (1.0 - abs(p.y)), exp(-abs(p.y) * m.sharpness) * (1.0 - abs(p.x)));
		float glow = (rays + m.core * exp(-d * d * 10.0)) * (1.0 - smoothstep(0.85, 1.0, d));
		v.light = s.tint.rgb * clamp(glow, 0.0, 1.0) * s.tint.a;
		return v;
	}
	// A mote: a small core in a wide faint halo; a wisp is all halo.
	float dot_shape = max(1.0 - length(s.uv - 0.5) * 2.0, 0.0);
	float body = s.variation > 1.5 ? dot_shape * dot_shape * dot_shape : dot_shape * dot_shape * 0.35 + smoothstep(0.55, 1.0, dot_shape);
	v.light = s.tint.rgb * clamp(body * s.tint.a, 0.0, 1.0);
	v.lit = s.variation < 0.5;
	return v;
}
