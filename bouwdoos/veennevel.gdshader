shader_type spatial;
// One puff of the mist on a boggy `Veld`, or at the feet of a kolver that
// wades in it: a soft, wispy blob that faces the camera. A puff fades out where it touches the ground or anything standing
// in it, above the top of the mist, close to the camera and wherever the
// ground under it is not bog (the field's bog mask). `veld.gd` sets the
// uniforms; the look is edited in the Mist group of the `Veld`.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled,
		diffuse_lambert_wrap, specular_disabled;

uniform vec4 colour : source_color = vec4(0.87, 0.9, 0.93, 1.0);
// How opaque one puff is at its heart.
uniform float thickness = 0.35;
// Height of the top of the mist above the field, in metres.
uniform float top = 0.7;
// Metres over which a puff fades into the ground, planks or a kolver.
uniform float soft_contact = 0.5;
// Metres from the camera: gone at the first, whole from the second.
uniform vec2 clear_near = vec2(1.5, 5.0);
// Which way the wisps inside a puff creep.
uniform vec2 drift = vec2(0.1, 0.05);
// 1 where the ground is bog, 0 where it is firm or open water. Without one
// (the mist at a wading kolver's feet) the puff shows everywhere.
uniform sampler2D bog : hint_default_white, filter_linear, repeat_disable;
// World to the bog mask: uv in x and z, height above the field in y.
uniform mat4 bog_from_world;
uniform sampler2D depth : hint_depth_texture, filter_nearest;

varying float seed;

// An integer hash: a float one gives each side of a cell edge its own value
// once the compiler reorders it, and the puffs show hard lines.
float hash(ivec2 p) {
	uvec2 q = uvec2(p) * uvec2(1597334673u, 3812015801u);
	uint h = (q.x ^ q.y) * 1597334673u;
	return float(h >> 8u) / 16777215.0;
}

float noise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + ivec2(1, 0)), f.x),
			mix(hash(i + ivec2(0, 1)), hash(i + ivec2(1, 1)), f.x), f.y);
}

void vertex() {
	// Face the camera, keep the particle's own scale.
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]),
			normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// The particle's random angle, used only to tell puffs apart.
	seed = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float blob = exp(-3.0 * dot(c, c)) * (1.0 - smoothstep(0.7, 1.0, length(c)));
	vec2 wisp = UV * vec2(2.0, 1.0) + vec2(seed * 3.1, seed * 1.7) - drift * TIME * 0.6;
	float n = noise(wisp) * 0.65 + noise(wisp * 2.3 + 11.0) * 0.35;
	float body = blob * mix(0.35, 1.0, smoothstep(0.25, 0.75, n));

	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 mask = (bog_from_world * vec4(world, 1.0)).xyz;
	float on_bog = texture(bog, mask.xz).r;
	float under_top = 1.0 - smoothstep(top * 0.35, top, mask.y);

	float scene = texture(depth, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	behind.xyz /= behind.w;
	float contact = clamp((VERTEX.z - behind.z) / soft_contact, 0.0, 1.0);
	float near = smoothstep(clear_near.x, clear_near.y, length(VERTEX));

	ALBEDO = colour.rgb;
	ALPHA = clamp(body * thickness * COLOR.a * on_bog * under_top * contact * near, 0.0, 1.0);
	// Lit from above, as a layer, not as a card.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = colour.rgb * 0.5;
}
