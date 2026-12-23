// The mist on a boggy `Veld`: one flat sheet that looks like a few thin veils
// floating above each other. Every pixel follows the view through the veils
// down to what lies behind, so they slide over each other as the camera moves,
// fade where they touch the ground, planks or a leg, and thicken towards the
// horizon. The veils drift apart from each other; where two fold over one
// another they shimmer, and faint lights wander underneath. Where a kolver
// wades the veils twist, part and light up, with a wake that closes behind it.
// `veld.gd` sets the uniforms; the look is edited in the Mist group of the
// `Veld`.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled,
		diffuse_lambert_wrap, specular_disabled;

// The veil on top and the one at the bottom; the others lie in between.
uniform vec3 colour : source_color = vec3(0.68, 0.74, 0.86);
uniform vec3 deep : source_color = vec3(0.36, 0.4, 0.62);
uniform vec3 glow_colour : source_color = vec3(0.5, 0.55, 1.0);
uniform float glow = 0.4;
uniform float wisps = 0.6;
// How much one veil hides where it is thickest, seen from straight above.
uniform float thickness = 0.5;
// Height of the top veil above the field, in metres.
uniform float top = 0.7;
// Metres from one fold to the next, metres per second the veils drift, and
// how fast they shift through each other.
uniform float veil_size = 7.0;
uniform vec2 drift = vec2(0.12, 0.05);
uniform float veil_speed = 1.0;
// Metres over which the mist comes up from the edge of the bog.
uniform float edge = 2.5;
// Metres from the camera within which the mist thins.
uniform float clear_near = 3.0;
// Metres over which a veil fades into what stands in it.
uniform float soft_contact = 0.45;

// What wades in it: `stirs` of them, each with the place it is in xy and the
// end of its wake in zw (world x and z), and how strong it is, 0 to 1.
const int MAX_STIRS = 8;
uniform vec4 stir_place[MAX_STIRS];
uniform float stir_strength[MAX_STIRS];
uniform int stirs = 0;
uniform float stir_amount = 1.0;
uniform float stir_reach = 1.3;

// Metres to the edge of the bog as a share of `bog_metres`: 0 outside it.
uniform sampler2D bog : hint_default_black, filter_linear, repeat_disable;
uniform float bog_metres = 8.0;
// Metres from the last place without mist at which it begins.
uniform float bog_margin = 0.6;
// World to the bog map: uv in x and z, height above the field in y.
uniform mat4 bog_from_world;
uniform sampler2D noise : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;

const int VEILS = 4;

void vertex() {
	// The sheet is only where the view enters the mist. With the camera inside
	// it (crouched, or a high mist) it sinks along, just below the eye.
	float eye = (bog_from_world * vec4(CAMERA_POSITION_WORLD, 1.0)).y;
	VERTEX.y = min(top, max(eye - 0.1, 0.05));
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 entry = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 dir = normalize(entry - eye);
	float eye_height = (bog_from_world * vec4(eye, 1.0)).y;
	float fall = max(-dir.y, 0.0001);

	float raw = texture(depth, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float scene = length(behind.xyz / behind.w);

	// The wakes, once, half way down.
	vec2 mid = eye.xz + dir.xz * max(eye_height - top * 0.5, 0.0) / fall;
	vec2 twist = vec2(0.0);
	float parted = 0.0;
	float stirred = 0.0;
	for (int i = 0; i < stirs; i++) {
		vec2 along = stir_place[i].zw - stir_place[i].xy;
		vec2 from_head = mid - stir_place[i].xy;
		float share = clamp(dot(from_head, along) / max(dot(along, along), 0.0001), 0.0, 1.0);
		vec2 away = from_head - along * share;
		float d = length(away) / stir_reach;
		float strength = stir_strength[i] * (1.0 - share) * stir_amount;
		float near = exp(-d * d * 1.6) * strength;
		parted = max(parted, exp(-d * d * 7.0) * strength);
		// A ring of light, just outside the hole.
		stirred = max(stirred, near * smoothstep(0.15, 0.6, d));
		twist += vec2(-away.y, away.x) * near * (1.6 + 0.5 * sin(TIME * 1.3 + d * 3.0));
	}

	float time = TIME * veil_speed;
	float slant = 1.0 / max(fall, 0.3);
	vec3 light = vec3(0.0);
	vec3 shade = vec3(0.0);
	float hidden = 0.0;
	float above = 0.0;
	vec2 fold = vec2(0.0);
	for (int i = 0; i < VEILS; i++) {
		float low = float(i) / float(VEILS - 1);
		float height = top * mix(1.0, 0.12, low);
		float far = (eye_height - height) / fall;
		vec2 at = eye.xz + dir.xz * far;
		vec2 map = (bog_from_world * vec4(at.x, entry.y, at.y, 1.0)).xz;
		float inland = texture(bog, map).r * bog_metres - bog_margin;

		vec2 p = (at + twist) / veil_size;
		// Each veil drifts its own way, turned a little against the last.
		float turn = 0.6 + float(i) * 1.1;
		mat2 turned = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec2 sweep = drift * TIME / veil_size;
		float slow = texture(noise, turned * (p - sweep) * 0.23 + float(i) * 0.37 + time * 0.0011).r;
		float fine = texture(noise, turned * (p - sweep * (1.3 + low)) * vec2(0.55, 0.8)
				+ (slow - 0.5) * 0.35 - time * vec2(0.0023, -0.0017)).r;
		// A veil is the crest of a fold: thin, bright, and soft on both sides.
		float crest = 1.0 - abs(fine * 2.0 - 1.0);
		crest = smoothstep(0.35, 1.0, crest);
		crest *= crest;
		float body = smoothstep(0.32, 0.72, slow);
		float veil = 0.05 + 0.85 * body + 0.35 * crest * (0.2 + 0.8 * body);

		// The edge laps in and out with the folds, never past the bog.
		float shore = smoothstep(0.0, edge, inland - (1.0 - slow) * edge * 0.6);
		float contact = clamp((scene - far) / soft_contact, 0.0, 1.0);
		float near = mix(0.12, 1.0, smoothstep(clear_near * 0.25, clear_near, far)) * step(0.0, far);
		float cover = veil * shore * contact * near * (1.0 - 0.85 * parted);
		float alpha = 1.0 - exp(-cover * thickness * 0.5 * slant);

		float shimmer = crest * above;
		above = crest * shore;
		float wander = texture(noise, at * 0.021 + vec2(time * 0.006, -time * 0.0045)).r
				* texture(noise, at.yx * 0.034 - vec2(time * 0.005, time * 0.0065)).r;
		float wisp = smoothstep(0.24, 0.6, wander) * (0.3 + 0.7 * low) * wisps * 4.0;
		vec3 shine = glow_colour * glow * (0.15 + 0.4 * body + 0.35 * crest + 1.2 * shimmer + wisp + stirred * 5.0);

		float seen = (1.0 - hidden) * alpha;
		shade += mix(colour, deep, low * (1.0 - 0.4 * crest)) * seen;
		light += shine * seen;
		fold += vec2(fine - 0.5, slow - 0.5) * seen;
		hidden += seen;
	}
	float share = max(hidden, 0.0001);
	ALBEDO = shade / share;
	EMISSION = light / share;
	ALPHA = hidden;
	// Lit from above, as a layer with soft folds in it.
	vec2 tilt = fold / share;
	NORMAL = normalize((VIEW_MATRIX * vec4(tilt.x, 1.0, tilt.y, 0.0)).xyz);
	BACKLIGHT = colour * 0.35;
}
