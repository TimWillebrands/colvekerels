// The storybook pass, on a quad that covers the screen: a thin ink line
// where depth or the facing of surfaces jumps, fading out with distance,
// then a vignette and a little paper grain. It is the first transparent
// thing drawn, so water, particles and spirits still draw over it.
shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

group_uniforms inkt;
uniform vec3 ink_color : source_color = vec3(0.10, 0.07, 0.12);
uniform float ink_strength : hint_range(0.0, 1.0) = 0.75;
// Line width in screen pixels.
uniform float thickness : hint_range(0.5, 4.0) = 1.0;
// How much a depth jump must be, as part of the distance, to draw a line.
uniform float depth_threshold : hint_range(0.001, 0.5) = 0.06;
uniform float depth_strength : hint_range(0.0, 1.0) = 1.0;
// How much two neighbours must face apart (1 - cosine) to draw a line.
uniform float normal_threshold : hint_range(0.01, 1.0) = 0.35;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.7;
// Lines fade between these distances, in metres, so the far town is not black.
uniform float fade_start = 18.0;
uniform float fade_end = 70.0;

group_uniforms rand;
uniform vec3 vignette_color : source_color = vec3(0.05, 0.04, 0.10);
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.55;
uniform float vignette_size : hint_range(0.1, 2.0) = 0.75;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;
// Grain pixels are this many screen pixels wide.
uniform float grain_size : hint_range(1.0, 6.0) = 2.0;
uniform float grain_fps = 10.0;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_projection) {
	float raw = texture(depth_texture, uv).r;
	vec4 view = inv_projection * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return -view.z / view.w;
}

vec3 view_normal(vec2 uv) {
	return normalize(texture(normal_roughness_texture, uv).xyz * 2.0 - 1.0);
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = thickness / VIEWPORT_SIZE;
	vec3 col = texture(screen_texture, uv).rgb;

	float d = linear_depth(uv, INV_PROJECTION_MATRIX);
	vec3 n = view_normal(uv);
	vec2 offsets[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	float depth_edge = 0.0;
	float normal_edge = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 o = uv + offsets[i];
		float dn = linear_depth(o, INV_PROJECTION_MATRIX);
		// Only the nearer side draws the line, so it hugs the silhouette.
		depth_edge = max(depth_edge, step(depth_threshold, (dn - d) / max(d, 0.001)));
		normal_edge = max(normal_edge, step(normal_threshold, 1.0 - dot(n, view_normal(o))));
	}
	float far = 1.0 - smoothstep(fade_start, fade_end, d);
	float sky = step(texture(depth_texture, uv).r, 0.0);
	float edge = max(depth_edge * depth_strength, normal_edge * normal_strength) * far * (1.0 - sky);
	col = mix(col, ink_color * (0.4 + 0.6 * col), edge * ink_strength);

	vec2 centred = (uv - 0.5) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	float vig = smoothstep(vignette_size * 0.45, vignette_size * 1.15, length(centred));
	col = mix(col, vignette_color * col * 2.0, vig * vignette_strength);

	vec2 grain_cell = floor(FRAGCOORD.xy / grain_size);
	float grain = hash(grain_cell + floor(TIME * grain_fps) * vec2(17.0, 31.0)) - 0.5;
	col *= 1.0 + grain * grain_strength * 2.0;

	ALBEDO = col;
}
