// A streak for particles that fly: the quad lies along the particle's Y
// (set "align Y to velocity" in the process material) and turns around that
// axis to face the camera. Width is the quad's X, length its Y.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 along = normalize(axis + vec3(0.0, 1e-6, 0.0));
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - centre);
	vec3 side = cross(along, to_camera);
	side = (length(side) < 1e-4 ? vec3(1.0, 0.0, 0.0) : normalize(side)) * length(MODEL_MATRIX[0].xyz);
	vec3 world = centre + side * VERTEX.x + axis * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float across = 1.0 - p.x * p.x;
	float lengthwise = 1.0 - pow(p.y, 3.0);
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(across * lengthwise, 0.0, 1.0) * COLOR.a;
}
