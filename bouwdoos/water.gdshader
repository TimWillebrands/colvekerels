// Calm water in the pixel look: colour by how deep it is beneath, the real
// sky mirrored at a low angle, lamp and sun light caught as pixel glints on
// the ripples, a pale line where it meets the bank.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.173, 0.373, 0.525);
uniform vec3 shallow : source_color = vec3(0.247, 0.498, 0.651);
uniform vec3 ripple_light : source_color = vec3(0.435, 0.69, 0.812);
uniform float clear_depth = 1.0;
// A tint over the mirrored sky at a low angle; the sky itself comes from
// the environment's reflections.
uniform vec3 sky_tint : source_color = vec3(0.95, 0.76, 0.6);
uniform float sky_tint_strength : hint_range(0.0, 1.0) = 0.12;
// How much light reaches the water's own colour.
uniform float diffuse : hint_range(0.0, 2.0) = 0.7;
// Glints: how bright, how narrow (a higher power is a smaller highlight) and
// where the highlight is cut into hard pixels.
uniform float glint_strength : hint_range(0.0, 20.0) = 6.0;
uniform float glint_power : hint_range(1.0, 512.0) = 40.0;
uniform float glint_cut : hint_range(0.0, 1.0) = 0.3;
// The part of the ripple pixels that can sparkle, and how often they change.
uniform float sparkle : hint_range(0.0, 1.0) = 0.3;
uniform float sparkle_fps = 4.0;
uniform vec2 flow = vec2(0.0, 0.15);
uniform float pixels_per_metre = 16.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying vec3 world_pos;
varying float sparkling;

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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// How much water lies between this surface and what is behind it.
	float raw = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	behind.xyz /= behind.w;
	float thickness = max(VERTEX.z - behind.z, 0.0);
	float depth = clamp(thickness / clear_depth, 0.0, 1.0);

	vec2 texel = floor(world_pos.xz * pixels_per_metre * 0.5) / (pixels_per_metre * 0.5);
	float t = TIME;
	float r1 = noise(texel * 0.7 + flow * t * 1.3 + vec2(t * 0.05, 0.0));
	float r2 = noise(texel * 1.9 - flow * t * 2.1 + vec2(0.0, t * 0.07));
	float ripple = r1 * 0.6 + r2 * 0.4;
	sparkling = step(1.0 - sparkle, hash(texel * 7.31 + floor(t * sparkle_fps) * 0.173));

	vec3 col = mix(shallow, deep, smoothstep(0.0, 1.0, depth));
	col = mix(col, ripple_light, smoothstep(0.66, 0.8, ripple) * 0.45);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	col = mix(col, sky_tint, fresnel * sky_tint_strength);
	// Foam where the water is very thin, broken up by the ripples.
	float foam = 1.0 - smoothstep(0.0, 0.12 + ripple * 0.12, thickness);
	col = mix(col, ripple_light * 1.25, foam * 0.7);

	ALBEDO = col;
	// Where it mirrors, it is not see-through.
	ALPHA = max(mix(0.55, 0.92, depth) + foam * 0.2, fresnel);
	ROUGHNESS = 0.04 + ripple * 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((r1 - 0.5) * 0.25, 0.0, (r2 - 0.5) * 0.25, 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL, LIGHT), 0.0) * diffuse / PI;
	// The highlight cut into hard pixels by the rippled normal.
	float highlight = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), glint_power);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * step(glint_cut, highlight) * sparkling * glint_strength * 0.1;
}
