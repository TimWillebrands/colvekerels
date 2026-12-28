// The ground of a Veld with hills or sand (`Landvorm`): the paint of
// veld.gdshader, laid along the slope so that a steep side shows square texels
// too, with sand (vertex colour blue) that the wind has rippled. Keep the two
// alike where they do the same. Painted in texels in world space
// (sfeer/korrel.gdshaderinc): slow fields of rank grass, moss and dead hay,
// trodden earth beside the roads (vertex colour red), wet mud along the water
// (green) and the bed below it. Rain stands in the mud.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://sfeer/korrel.gdshaderinc"

uniform vec3 grass : source_color = vec3(0.416, 0.604, 0.235);
uniform vec3 grass_shade : source_color = vec3(0.247, 0.431, 0.2);
uniform vec3 grass_light : source_color = vec3(0.561, 0.722, 0.29);
uniform vec3 hay : source_color = vec3(0.788, 0.635, 0.306);
uniform vec3 earth : source_color = vec3(0.541, 0.416, 0.282);
uniform vec3 mud : source_color = vec3(0.353, 0.29, 0.212);
uniform float patchiness : hint_range(0.0, 1.0) = 0.6;
// How much dry grass shows in the green.
uniform float hay_amount : hint_range(0.0, 1.0) = 0.35;
// How uneven the ground lies under the light: 0 is a smooth sheet.
uniform float relief : hint_range(0.0, 1.0) = 0.4;
// How much wet mud shines: lamps and sky lie on it.
uniform float sheen : hint_range(0.0, 1.0) = 0.7;
// How far one texel of paint lies from the next.
uniform float grit : hint_range(0.0, 0.5) = 0.2;

uniform vec3 sand : source_color = vec3(0.66, 0.565, 0.373);
uniform vec3 sand_shade : source_color = vec3(0.435, 0.36, 0.25);
uniform vec3 sand_light : source_color = vec3(0.804, 0.714, 0.522);
// Green in the sand.
uniform float sand_green : hint_range(0.0, 1.0) = 0.35;
uniform float ripples : hint_range(0.0, 1.0) = 0.5;

varying vec3 world_pos;
varying vec3 world_up;

// Every octave is turned, so the lattice of the noise never lines up.
const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

// In whole numbers: a hash in floats rounds differently from call to call, and
// then the cells of the noise do not meet.
float hash(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	return float((n ^ (n >> 13u)) & 65535u) / 65535.0;
}

// Value (x) and slope (yz) of soft noise.
vec3 noise_slope(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
			du * (vec2(b - a, c - a) + k * u.yx));
}

float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		total += noise_slope(p).x * amp;
		p = TURN * p * 2.03 + vec2(17.1, 9.3);
		amp *= 0.5;
	}
	return total;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	// Metres of ground in one pixel: detail finer than that is left out.
	float pixel = length(fwidth(world_pos));
	vec3 up = normalize(world_up);
	// On a steep side the paint runs down the slope instead of across the map.
	vec2 flat_at = world_pos.xz;
	if (up.y < 0.82) {
		flat_at = abs(up.x) > abs(up.z) ? vec2(world_pos.y * 1.25, world_pos.z) : vec2(world_pos.x, world_pos.y * 1.25);
	}
	// Everything below is painted texel by texel.
	vec2 at = in_texels(flat_at, pixel);
	float near = 1.0 - smoothstep(0.08, 0.4, pixel);
	float close = 1.0 - smoothstep(0.02, 0.12, pixel);

	// Slow fields, clumps within them, and two quiet layers of dabs. The slow
	// ones lie on the map, so they run on over the edge of a steep side.
	vec2 map = in_texels(world_pos.xz, pixel);
	float big = fbm(TURN * map * 0.055);
	float clumps = fbm(map * 0.42 + big * 2.0 + 3.7);
	vec3 dab = noise_slope(TURN * at * 1.9 + clumps * 1.5);
	vec3 fleck = noise_slope(TURN * TURN * at * vec2(6.5, 5.2));
	float mottle = (dab.x - 0.5) * near * 0.6 + (fleck.x - 0.5) * close * 0.4;

	vec3 col = mix(grass_shade, grass, smoothstep(0.22, 0.62, big + (clumps - 0.47) * patchiness + mottle * 0.12));
	col = mix(col, grass_light, smoothstep(0.42, 0.72, big * 0.45 + clumps * 0.6) * patchiness * 0.7);
	// The world lies a little unsaturated, so lamps and coats carry.
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))) * vec3(1.08, 1.0, 0.8), 0.18);
	float dry = smoothstep(0.5, 0.78, clumps * 0.7 + (1.0 - big) * 0.35 + mottle * 0.15);
	col = mix(col, hay * 0.8, dry * hay_amount * 0.6);
	col *= 1.0 + mottle * 0.2;
	// Blades: strokes of the brush, every texel its own tone.
	float blades = grain(TURN * at, pixel);
	col *= 1.0 + blades * grit * 2.2;

	// Sand: bare where it is steep, tufted where it lies still.
	float steep = smoothstep(0.93, 0.8, up.y);
	float tuft = smoothstep(0.62 - sand_green * 0.3, 0.7 - sand_green * 0.3, clumps + mottle * 0.1);
	float sandy = clamp(COLOR.b * 1.5 - 0.25 + (clumps - 0.47) * 0.9 * (1.0 - COLOR.b), 0.0, 1.0);
	sandy = smoothstep(0.3, 0.6, sandy) * (1.0 - tuft * (1.0 - steep) * 0.85);
	vec2 wind = map * mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94));
	float wave = wind.x * 11.0 + sin(wind.y * 1.3 + clumps * 5.0) * 1.4 + big * 9.0;
	float ripple = sin(wave) * near * (1.0 - steep) * ripples;
	vec3 beach = mix(sand_shade, sand, smoothstep(0.2, 0.55, big + (clumps - 0.47) * 0.5));
	beach = mix(beach, sand_light, smoothstep(0.45, 0.75, clumps) * 0.5);
	beach *= 1.0 + mottle * 0.16 + ripple * 0.09 + blades * grit * 1.2;
	col = mix(col, beach, sandy);

	// Trodden earth beside the road: a wandering, soft border through a fringe
	// of dry grass.
	float ragged = (clumps - 0.47) * 1.1 + mottle * 0.16;
	float worn = smoothstep(0.3, 0.72, COLOR.r + ragged);
	float fringe = worn * (1.0 - worn) * 4.0;
	vec3 soil = mix(earth, mud, 0.15 + 0.4 * smoothstep(0.35, 0.65, dab.x * 0.4 + big * 0.6));
	soil = mix(soil, sand_shade * 0.95, sandy * 0.7);
	soil *= 1.0 + mottle * 0.22 + grain(at.yx, pixel) * grit * 1.6;
	col = mix(col, soil, worn);
	col = mix(col, hay * 0.7, fringe * hay_amount * 0.35);

	// Wet mud on the banks, darker the lower it lies.
	float wet = smoothstep(0.25, 0.85, COLOR.g + ragged * 0.6);
	col = mix(col, mix(mud, grass_shade, 0.3) * (1.0 + mottle * 0.2), wet * 0.7);
	float below = smoothstep(0.0, 0.6, -world_pos.y);
	col = mix(col, mud * (0.8 + 0.3 * clumps), below);
	wet = max(wet, below);

	// Soft lumps for the light to lie on; mud is smoother than turf.
	vec2 slope = (dab.yz * TURN * 0.22 * near + (fleck.yz * vec2(1.0, 0.8)) * TURN * TURN * 0.2 * close) * relief;
	slope *= 1.0 - 0.5 * wet;
	// The grain stands up a little too, so a lamp picks out the turf.
	slope += vec2(blades, grain(at + 3.7, pixel)) * relief * 0.35 * (1.0 - wet);
	slope *= 1.0 - 0.6 * sandy;
	slope += vec2(0.94, 0.34) * cos(wave) * 0.35 * near * (1.0 - steep) * ripples * sandy * (1.0 - worn);
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz);

	ALBEDO = col;
	// Trodden earth keeps some damp in its hollows.
	float shine = max(wet * (0.75 + 0.25 * smoothstep(0.7, 0.3, dab.x)), (1.0 - sandy) * worn * 0.45 * smoothstep(0.6, 0.25, dab.x));
	ROUGHNESS = mix(0.95, 0.35, shine * sheen);
	SPECULAR = mix(0.2, 0.35, shine * sheen);
}
