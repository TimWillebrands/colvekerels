// Cobbles in the pixel look of the models. UV is in metres: across the road
// (0 at its left edge, `width` at its right) and along it. Stones near the
// edge are dropped here and there, so the edge is ragged, not ruled.
shader_type spatial;
render_mode cull_disabled;

#include "res://sfeer/pixellicht.gdshaderinc"

uniform vec3 stone : source_color = vec3(0.553, 0.541, 0.502);
uniform vec3 stone_shade : source_color = vec3(0.435, 0.424, 0.392);
uniform vec3 stone_light : source_color = vec3(0.663, 0.651, 0.608);
uniform vec3 stone_warm : source_color = vec3(0.62, 0.52, 0.42);
uniform vec3 joint : source_color = vec3(0.42, 0.36, 0.29);
uniform float pixels_per_metre = 16.0;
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

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	vec2 texel = (floor(uv * pixels_per_metre) + 0.5) / pixels_per_metre;
	PIXEL_LIGHT_TEXEL(uv * pixels_per_metre);
	float fade = clamp(length(fwidth(uv)) * pixels_per_metre * 0.4 - 0.3, 0.0, 1.0);

	// Which stone this texel is in, and where in it.
	float edge_in = min(texel.x, width - texel.x);
	if (length_ > 0.0) {
		edge_in = min(edge_in, min(texel.y, length_ - texel.y));
	}
	bool in_kerb = kerb > 0.0 && edge_in > margin && edge_in < margin + kerb && square_pattern < 0.5;
	vec2 size = in_kerb ? vec2(0.75, kerb) : cobble;
	// Rows run along the road: x across, y along. Kerbs are stones laid long.
	vec2 p = in_kerb ? vec2(texel.y, edge_in - margin) : texel;
	float row = floor(p.y / size.y);
	p.x += hash(vec2(row, 3.0)) * size.x;
	vec2 cell = vec2(floor(p.x / size.x), row);
	vec2 local = vec2(fract(p.x / size.x), fract(p.y / size.y)) * size;
	vec2 to_edge = min(local, size - local);
	float seam = min(to_edge.x, to_edge.y);
	float h = hash(cell + (in_kerb ? 71.0 : 0.0));
	float h2 = hash(cell * 1.7 + 13.0);

	// Ragged edge: in the margin, drop some stones, more toward the outside.
	if (edge_in < margin) {
		float keep = edge_in / margin;
		if (h2 > keep * 1.3 - 0.1) {
			discard;
		}
	}

	vec3 col = mix(stone_shade, stone, 0.45 + 0.55 * smoothstep(0.0, 0.7, h));
	col = mix(col, stone_light, smoothstep(0.75, 1.0, h) * 0.8);
	col = mix(col, stone_warm, step(0.78, h2) * 0.45);
	// Each cobble is domed: lighter toward its top-left, darker toward the joint.
	vec2 rel = local / size - 0.5;
	float dome = clamp(0.5 - rel.x * 0.6 - rel.y * 0.6, 0.0, 1.0);
	col *= 0.93 + 0.14 * dome;
	float joint_px = 1.0 / pixels_per_metre;
	float is_joint = step(seam, joint_px * 0.99);
	col = mix(col, joint, is_joint);
	// From afar the pattern blurs into its average.
	vec3 average = mix(mix(stone_shade, stone, 0.7), joint, 0.15);
	col = mix(col, average, fade);

	ALBEDO = col;
	ROUGHNESS = mix(0.82, 0.95, is_joint);
	SPECULAR = 0.3;
}
