// The ground of a Veld: grass in patches, trodden earth beside the roads
// (vertex colour red), wet mud along the water (green) and the bed below it.
// Painted in world space at the 16 pixels per metre of the models.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://sfeer/pixellicht.gdshaderinc"

uniform vec3 grass : source_color = vec3(0.416, 0.604, 0.235);
uniform vec3 grass_shade : source_color = vec3(0.247, 0.431, 0.2);
uniform vec3 grass_light : source_color = vec3(0.561, 0.722, 0.29);
uniform vec3 earth : source_color = vec3(0.541, 0.416, 0.282);
uniform vec3 mud : source_color = vec3(0.353, 0.29, 0.212);
uniform float patchiness : hint_range(0.0, 1.0) = 0.6;
uniform float pixels_per_metre = 16.0;

varying vec3 world_pos;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		total += noise(p) * amp;
		p = p * 2.03 + vec2(17.1, 9.3);
		amp *= 0.5;
	}
	return total;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Snap to the texel grid of the models, fading the finest detail out with
	// distance so it does not shimmer.
	vec2 texel = floor(world_pos.xz * pixels_per_metre) / pixels_per_metre;
	PIXEL_LIGHT_TEXEL(world_pos.xz * pixels_per_metre);
	float fine_fade = 1.0 - clamp(length(fwidth(world_pos.xz)) * pixels_per_metre * 0.5 - 0.5, 0.0, 1.0);

	// Big soft patches of darker and lighter grass, then clumps, then blades.
	float big = fbm(world_pos.xz * 0.06);
	float clumps = fbm(texel * 0.55 + 3.7);
	float blades = hash(texel * 1.7);
	vec3 col = mix(grass_shade, grass, smoothstep(0.25, 0.6, big + (clumps - 0.5) * patchiness));
	col = mix(col, grass_light, smoothstep(0.55, 0.85, big * 0.6 + clumps * 0.6) * patchiness);
	col *= 1.0 + (blades - 0.5) * 0.16 * fine_fade;
	// Not quite so lush: a touch of hay in the green.
	col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))) * vec3(1.08, 1.0, 0.8), 0.18);
	// A few dry, yellowed blades and some tiny flowers.
	float fleck = hash(texel * 0.91 + 11.0);
	col = mix(col, grass_light * vec3(1.15, 1.05, 0.7), step(0.985, fleck) * fine_fade * 0.7);
	col = mix(col, vec3(0.93, 0.89, 0.78), step(0.9975, hash(texel * 1.31 + 5.0)) * fine_fade * smoothstep(0.4, 0.7, big));

	// Trodden earth beside the road, with a ragged edge and pebbles.
	float ragged = (fbm(texel * 0.9) - 0.5) * 0.7;
	float worn = smoothstep(0.35, 0.65, COLOR.r + ragged);
	vec3 soil = earth * (0.9 + 0.2 * fbm(texel * 2.1));
	soil = mix(soil, vec3(0.62, 0.6, 0.55), step(0.97, hash(texel * 0.77 + 2.0)) * fine_fade);
	col = mix(col, soil, worn);

	// Wet mud on the banks, darker the lower it lies.
	float wet = smoothstep(0.2, 0.8, COLOR.g + ragged * 0.5);
	vec3 bank = mix(mud, grass_shade, 0.35);
	col = mix(col, bank, wet * 0.6);
	float below = clamp(-world_pos.y / 0.6, 0.0, 1.0);
	col = mix(col, mud * (0.85 + 0.25 * clumps), below);

	ALBEDO = col;
	ROUGHNESS = 0.95 - wet * 0.25;
	SPECULAR = 0.2;
}
