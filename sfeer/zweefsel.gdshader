// What drifts in the air around the eye: dust, fireflies or wisps. Every mote
// has a fixed place in a box that repeats through the world, and is drawn in
// the copy of the box around the camera. So they stay where they are when the
// camera moves, never run out, and need no script to follow the camera.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled,
		specular_disabled, ambient_light_disabled, fog_disabled, skip_vertex_transform;

// 0 dust: shows only where the sun falls on it. 1 fireflies: blink and glow by
// themselves. 2 wisps: large, faint and slow, low over the ground.
uniform int kind : hint_enum("Dust", "Fireflies", "Wisps") = 0;
// How many there are in the box; the swarm in zweefsel.tscn has room for 2000.
uniform int amount : hint_range(0, 2000) = 400;
uniform vec3 colour : source_color = vec3(1.0, 0.85, 0.6);
uniform float brightness : hint_range(0.0, 8.0) = 1.0;
// Radius in metres.
uniform float size : hint_range(0.002, 1.0) = 0.02;
// Width, height and depth of the box, in metres.
uniform vec3 box = vec3(24.0, 9.0, 24.0);
// Metres per second they all drift, and how far each strays by itself.
uniform vec3 drift = vec3(0.12, 0.015, 0.06);
uniform float stray : hint_range(0.0, 4.0) = 0.4;
// Height above y = 0 over which they thin out; 0 is everywhere.
uniform float ceiling : hint_range(0.0, 40.0) = 0.0;
// Metres from the eye within which none is drawn.
uniform float clear_near : hint_range(0.1, 6.0) = 1.2;

varying flat float shine;

vec3 hash3(float n) {
	vec3 p = fract(vec3(n) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	vec3 home = hash3(id);
	vec3 dice = hash3(id + 917.0);
	vec3 phase = dice * 6.2831853;
	vec3 at = home * box + drift * TIME * (0.6 + 0.8 * dice.x);
	at += sin(TIME * (0.25 + 0.35 * dice.yzx) + phase) * stray;
	vec3 corner = CAMERA_POSITION_WORLD - box * 0.5;
	at = corner + mod(at - corner, box);

	// Softly gone at the walls of the box, close to the eye and up high.
	vec3 edge = abs(at - CAMERA_POSITION_WORLD) / (box * 0.5);
	float far = length(at - CAMERA_POSITION_WORLD);
	shine = 1.0 - smoothstep(0.7, 1.0, max(edge.x, max(edge.y, edge.z)));
	shine *= smoothstep(clear_near, clear_near * 2.0, far);
	if (ceiling > 0.0) {
		shine *= 1.0 - smoothstep(ceiling * 0.5, ceiling, at.y);
	}
	shine *= 0.4 + 0.6 * dice.z;
	shine *= INSTANCE_ID < amount ? 1.0 : 0.0;
	if (kind == 1) {
		float blink = 0.5 + 0.5 * sin(TIME * (0.7 + dice.x) + phase.y);
		shine *= 0.06 + 0.94 * blink * blink * blink;
	} else if (kind == 2) {
		shine *= 0.55 + 0.45 * sin(TIME * 0.3 + phase.z);
	}

	vec3 view = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float radius = shine > 0.001 ? size * (0.6 + 0.8 * dice.y) : 0.0;
	// A wisp is a shred of mist, drawn out sideways.
	vec2 shape = kind == 2 ? vec2(1.5 + dice.x, 0.5) : vec2(1.0);
	VERTEX = view + vec3((UV - 0.5) * 2.0 * radius * shape, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float away = length(UV - 0.5) * 2.0;
	float dot_shape = max(1.0 - away, 0.0);
	// A small core in a wide faint halo; a wisp is all halo.
	float body = kind == 2 ? dot_shape * dot_shape * dot_shape
			: dot_shape * dot_shape * 0.35 + smoothstep(0.55, 1.0, dot_shape);
	ALPHA = clamp(body * shine, 0.0, 1.0);
	if (kind == 0) {
		ALBEDO = colour * brightness;
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = colour * brightness;
	}
}

void light() {
	// Dust has no side: it takes the light as it comes, shadow and all, and
	// most of all with the light behind it.
	if (kind == 0) {
		float behind = max(dot(-VIEW, LIGHT), 0.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.12 + 0.6 * behind * behind) / PI;
	}
}
