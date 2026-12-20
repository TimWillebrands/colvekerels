// A four-pointed glint for particles: a soft core with two thin rays.
// Additive, so it reads as light; colour and fade come from the particle.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// How thin the rays are: higher is thinner.
uniform float sharpness = 14.0;
// How much of the glow is the round core.
uniform float core = 0.6;

void vertex() {
	// Face the camera, keep the particle's own spin and size (as Godot's
	// particle billboard does).
	mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float spin = INSTANCE_CUSTOM.x;
	world = world * mat4(vec4(cos(spin), -sin(spin), 0.0, 0.0), vec4(sin(spin), cos(spin), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * world;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float rays = max(exp(-abs(p.x) * sharpness) * (1.0 - abs(p.y)), exp(-abs(p.y) * sharpness) * (1.0 - abs(p.x)));
	float glow = rays + core * exp(-d * d * 10.0);
	glow *= 1.0 - smoothstep(0.85, 1.0, d);
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(glow, 0.0, 1.0) * COLOR.a;
}
