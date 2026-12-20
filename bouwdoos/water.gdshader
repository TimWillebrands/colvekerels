// Calm water in the pixel look: colour by how deep it is beneath, ripples
// that catch the low sun, a pale line where it meets the bank.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.173, 0.373, 0.525);
uniform vec3 shallow : source_color = vec3(0.247, 0.498, 0.651);
uniform vec3 light : source_color = vec3(0.435, 0.69, 0.812);
uniform float clear_depth = 1.0;
// What the water mirrors at a low angle: the evening sky.
uniform vec3 sky_tint : source_color = vec3(0.95, 0.76, 0.6);
uniform vec2 flow = vec2(0.0, 0.15);
uniform float pixels_per_metre = 16.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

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

	vec3 col = mix(shallow, deep, smoothstep(0.0, 1.0, depth));
	col = mix(col, light, smoothstep(0.66, 0.8, ripple) * 0.45);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	col = mix(col, sky_tint, fresnel * 0.6);
	// Foam where the water is very thin, broken up by the ripples.
	float foam = 1.0 - smoothstep(0.0, 0.12 + ripple * 0.12, thickness);
	col = mix(col, light * 1.25, foam * 0.7);

	ALBEDO = col;
	ALPHA = mix(0.55, 0.92, depth) + foam * 0.2;
	ROUGHNESS = 0.08 + ripple * 0.12;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((r1 - 0.5) * 0.25, 0.0, (r2 - 0.5) * 0.25, 0.0)).xyz);
}
