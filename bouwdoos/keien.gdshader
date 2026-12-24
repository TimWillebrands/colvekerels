// Cobbles, painted in texels (sfeer/korrel.gdshaderinc): worn stones in dark
// joints, each a slightly other tone, domed so that the moon and the lamps
// rake over them, with moss in the joints and rain standing in the hollows,
// where the lamps lie mirrored. UV is in
// metres: across the road (0 at its left edge, `width` at its right) and along
// it. Stones near the edge are missing here and there, so the edge is ragged,
// not ruled. Everything is measured in stones, so a mesh with another UV scale
// only needs another `cobble`.
shader_type spatial;
render_mode cull_disabled;

#include "res://sfeer/korrel.gdshaderinc"

uniform vec3 stone : source_color = vec3(0.553, 0.541, 0.502);
uniform vec3 stone_shade : source_color = vec3(0.435, 0.424, 0.392);
uniform vec3 stone_light : source_color = vec3(0.663, 0.651, 0.608);
uniform vec3 stone_warm : source_color = vec3(0.62, 0.52, 0.42);
uniform vec3 joint : source_color = vec3(0.29, 0.245, 0.2);
// How much of a stone's size the joint around it takes.
uniform float joint_width : hint_range(0.0, 0.4) = 0.09;
// 0: nearly square stones. 1: oval ones.
uniform float roundness : hint_range(0.0, 1.0) = 0.55;
// How steeply a stone falls away to its joints: 0 is flat paving.
uniform float dome : hint_range(0.0, 1.5) = 0.6;
// How many stones are worn and damp, and take a sheen: 0 none, 1 all.
uniform float damp : hint_range(0.0, 1.0) = 0.45;
// How much of the paving lies under rain water: 0 dry, 1 a sheet.
uniform float puddles : hint_range(0.0, 1.0) = 0.35;
// Moss in the joints: its colour, and how many joints have it.
uniform vec3 moss : source_color = vec3(0.16, 0.25, 0.11);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.45;
// How far one texel of paint lies from the next.
uniform float grit : hint_range(0.0, 0.5) = 0.16;
// Size of one cobble along and across the rows, in metres.
uniform vec2 cobble = vec2(0.375, 0.3125);
// Total width the UV runs over, and how much of it at each side is the
// ragged margin where stones may be missing.
uniform float width = 4.0;
uniform float margin = 0.3;
// Kerb: a row of long stones along each edge, inside the margin. 0 for none.
uniform float kerb = 0.25;
// 0: rows run along the road. 1: plain rows in both directions (a square).
uniform float square_pattern = 0.0;
// Along the length too (for a square): the ragged margin at both ends.
uniform float length_ = 0.0;

// In whole numbers: a hash in floats rounds differently from call to call, and
// then the cells of the noise do not meet.
float hash(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	return float((n ^ (n >> 13u)) & 65535u) / 65535.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Metres from a place to the nearest outer edge.
float inside(vec2 p) {
	float d = min(p.x, width - p.x);
	if (length_ > 0.0) {
		d = min(d, min(p.y, length_ - p.y));
	}
	return d;
}

void fragment() {
	// How much of a stone one pixel covers.
	float metres = length(fwidth(UV));
	float pixel = metres / min(cobble.x, cobble.y);
	float far = smoothstep(0.25, 0.9, pixel);
	// Everything below is painted texel by texel.
	vec2 uv = in_texels(UV, metres);

	float edge_in = inside(uv);
	bool in_kerb = kerb > 0.0 && square_pattern < 0.5 && edge_in > margin && edge_in < margin + kerb;
	vec2 size = in_kerb ? vec2(0.75, kerb) : cobble;
	// Rows run along the road: x across, y along. Kerbs are stones laid long.
	// Laid by hand: no joint is quite straight.
	vec2 sway = vec2(noise(uv / cobble * 0.7), noise(uv / cobble * 0.7 + 31.0)) - 0.5;
	vec2 p = in_kerb ? vec2(uv.y, edge_in - margin) : uv + sway * cobble * 0.22;
	float row = floor(p.y / size.y);
	float shift = hash(vec2(row, 3.0));
	vec2 grid = vec2(p.x / size.x + shift, p.y / size.y);
	vec2 cell = floor(grid);
	float h = hash(cell + (in_kerb ? 71.0 : 0.0));
	float h2 = hash(cell + vec2(113.0, 57.0));
	float h3 = hash(cell + vec2(-219.0, 341.0));

	// The stone in its cell: a rounded shape, `m` is 0 in its middle and 1 at
	// its rim.
	vec2 half_size = 0.5 - joint_width * (vec2(0.4) + 0.6 * vec2(h2, h3));
	vec2 at = (fract(grid) - 0.5) / half_size;
	float n = mix(9.0, 2.4, roundness);
	vec2 a = abs(at);
	float m = pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
	float soft = max(0.04, pixel);
	float body = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, m);
	if (kerb > 0.0 && square_pattern < 0.5 && !in_kerb) {
		// A cobble that is cut by the kerb has a joint there.
		float cut = min(abs(edge_in - margin), abs(edge_in - margin - kerb)) / cobble.x;
		body *= smoothstep(0.0, 0.05 + soft, cut);
	}

	// Ragged edge: in the margin, drop some stones, more toward the outside,
	// and lay no mortar around the last ones.
	if (edge_in < margin) {
		vec2 middle = in_kerb ? uv : vec2((cell.x + 0.5 - shift) * size.x, (cell.y + 0.5) * size.y);
		float keep = (inside(middle) - 0.35 * min(size.x, size.y)) / margin;
		float mortar = smoothstep(0.35, 1.0, edge_in / margin + sway.x * 0.6);
		if (h2 > keep * 1.4) {
			body = 0.0;
		}
		if (max(body, mortar) < 0.5) {
			discard;
		}
	}

	// Tone: every stone its own, with a slow wash of damp over the whole.
	float wash = noise(uv / cobble * 0.13 + 7.0);
	vec3 col = mix(stone_shade, stone, 0.35 + 0.65 * smoothstep(0.0, 0.65, h));
	col = mix(col, stone_light, smoothstep(0.7, 1.0, h) * 0.6);
	col = mix(col, stone_warm, smoothstep(0.78, 0.9, h3) * 0.45);
	// A worn, lighter crown and a soft dab of colour that is no one's outline.
	col *= 1.04 - 0.14 * m * m + 0.12 * (sway.x + sway.y);
	float wet = smoothstep(1.0 - damp - 0.25, 1.0 - damp + 0.25, wash * 0.7 + h2 * 0.3);
	// The brush: every texel its own tone, in strokes that lie another way on
	// every stone, and a chipped, darker rim.
	vec2 turned = h3 > 0.5 ? uv : uv.yx;
	col *= 1.0 + grain(turned + h * 7.0, metres) * grit * 2.0;
	col *= 1.0 - 0.22 * smoothstep(0.55, 1.0, m) * (0.5 + korrel_hash(floor(uv * TEXELS)));
	vec3 mortar_col = mix(joint, stone_shade * 0.55, 0.35) * (1.0 + grain(uv, metres) * grit * 2.5);
	float mossy = smoothstep(1.0 - moss_amount, 1.0 - moss_amount * 0.6, noise(uv / cobble * 0.55 + 5.0) * 0.75 + h2 * 0.25);
	mortar_col = mix(mortar_col, moss * (1.0 + grain(uv.yx, metres) * grit * 3.0), mossy);
	col = mix(col, moss, mossy * 0.25 * smoothstep(0.4, 1.0, m));
	col = mix(mortar_col, col, body);
	// From afar the pattern settles into its average.
	vec3 average = mix(mix(stone_shade, stone, 0.8), mortar_col, 0.2);
	col = mix(col, average * (0.96 + 0.08 * wash), far);
	col *= 1.0 - 0.18 * wet;

	// Rain stands in the hollows: first in the joints, then over the low
	// stones. Water is flat, dark and a mirror.
	float pool = smoothstep(1.0 - puddles - 0.12, 1.0 - puddles + 0.12, noise(uv / cobble * 0.21 + 13.0) * 0.8 + wash * 0.2);
	float crown = body * (1.0 - m * m) * (0.55 + 0.45 * h);
	float flood = clamp(pool * 1.7 - crown * 1.1, 0.0, 1.0) * (1.0 - far * 0.5);
	col = mix(col, col * 0.42, flood);

	// The dome, and a slight lean of every stone, in the plane of the UV.
	// A worn sett: flat on top, falling off only near its rim, and set askew.
	vec2 slope = sign(at) * pow(min(a, vec2(1.0)), vec2(3.4)) * min(size.x, size.y) / size * dome;
	slope += (vec2(h, h2) - 0.5) * 0.42 * dome;
	slope *= body * (1.0 - far);
	slope *= 1.0 - flood;
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec3 across = cross(py, NORMAL);
	vec3 along = cross(NORMAL, px);
	float turn = sign(dot(px, across));
	vec3 tangent = normalize((across * dFdx(UV.x) + along * dFdy(UV.x)) * turn);
	vec3 bitangent = normalize((across * dFdx(UV.y) + along * dFdy(UV.y)) * turn);
	NORMAL = normalize(NORMAL + tangent * slope.x + bitangent * slope.y);

	ALBEDO = col;
	float rough = mix(0.74 + 0.1 * h3, 0.42 + 0.12 * h3, wet);
	ROUGHNESS = mix(mix(mix(0.95, rough, body), mix(0.85, 0.55, wet), far), 0.07, flood);
	SPECULAR = mix(mix(0.15, 0.4, body), 0.6, flood);
}
