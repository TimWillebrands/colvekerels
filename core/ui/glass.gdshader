// Glass, for the parts of a tool that float over its content (slarp/ui/): a drop of
// water with a round edge. The edge is a lens that bends what lies behind it; the middle
// is frosted and takes the colour of the pane, so that words on it stay readable.
//
// One canvas item is one pane, or two that melt together like drops: a menu and the
// button it comes out of. `drawer.gd` draws a box around them and sets the numbers.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D behind : hint_screen_texture, filter_linear_mipmap, repeat_disable;
// Where the pointer is, in pixels, and how strong its light is: glass answers to a hand.
uniform vec2 pointer = vec2(-9999.0);

// All in pixels of the canvas item. A box is x, y, w, h.
instance uniform vec4 box = vec4(0.0);
instance uniform vec4 other = vec4(0.0);    // the second drop; without a width there is none
// How round the box and the other are, how far two drops reach for each other, and how
// wide the edge that bends is.
instance uniform vec4 form = vec4(16.0, 16.0, 0.0, 14.0);
instance uniform vec4 tint : source_color = vec4(0.03, 0.17, 0.2, 0.6);
// How frosted (0..1), how strong the edge bends in pixels, how far the shadow goes, and
// how much of it all there is (0..1).
instance uniform vec4 look = vec4(1.0, 26.0, 24.0, 1.0);

const vec2 SUN = vec2(-0.55, -0.835);        // the light comes from above, a little from the left

varying vec2 at;

void vertex() {
	at = VERTEX;
}

float round_box(vec2 p, vec4 b, float r) {
	vec2 half_size = b.zw * 0.5;
	r = min(r, min(half_size.x, half_size.y));
	vec2 q = abs(p - b.xy - half_size) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float shape(vec2 p) {
	float one = round_box(p, box, form.x);
	if (other.z <= 0.0) {
		return one;
	}
	float two = round_box(p, other, form.y);
	float k = max(form.z, 0.001);
	float h = clamp(0.5 + 0.5 * (two - one) / k, 0.0, 1.0);
	return mix(two, one, h) - k * h * (1.0 - h);
}

// The picture behind, frosted by `level` halvings. The rings hide the blocks of the small
// pictures it is taken from.
vec3 frosted(vec2 uv, vec2 pixel, float level) {
	float wide = exp2(level) * 0.75;
	vec3 sum = textureLod(behind, uv, level).rgb * 2.0;
	for (int i = 0; i < 6; i++) {
		float turn = float(i) * 1.0471976 + 0.4;
		vec2 way = vec2(cos(turn), sin(turn)) * pixel * wide;
		sum += textureLod(behind, uv + way, level).rgb;
		sum += textureLod(behind, uv - way.yx * 1.9, level).rgb * 0.5;
	}
	return sum / 11.0;
}

// A little noise, less than one step of a colour: a smooth dark plane has no bands then.
float grain(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5;
}

void fragment() {
	float d = shape(at);
	float cover = clamp(0.5 - d, 0.0, 1.0);
	float all = look.w;

	// The shadow falls a little down.
	float under = look.z > 0.0 ? shape(at - vec2(0.0, look.z * 0.28)) : 1000.0;
	float shade = look.z > 0.0 ? 0.42 * pow(clamp(1.0 - under / look.z, 0.0, 1.0), 2.2) : 0.0;
	shade *= all * (1.0 - cover);

	if (cover <= 0.0) {
		COLOR = vec4(0.0, 0.0, 0.0, shade);
	} else {
		vec2 step_x = vec2(0.75, 0.0);
		vec2 out_there = vec2(shape(at + step_x.xy) - shape(at - step_x.xy), shape(at + step_x.yx) - shape(at - step_x.yx));
		vec2 n = length(out_there) > 0.0001 ? normalize(out_there) : vec2(0.0);

		// How steep the glass is here: straight up at the edge, flat from `edge` inward.
		float edge = max(form.w, 1.0);
		float inward = clamp(-d / edge, 0.0, 1.0);
		float away = 1.0 - inward;
		float steep = away * away * away;
		vec2 bend = -n * steep * look.y * all;

		vec2 pixel = SCREEN_PIXEL_SIZE;
		float level = mix(0.6, 5.2, look.x) * mix(1.0, 0.35, steep);
		vec3 seen;
		if (look.x > 0.7 && steep < 0.002) {
			seen = frosted(SCREEN_UV, pixel, level);
		} else {
			// At the edge the colours part a little, as in a real lens.
			seen.r = frosted(SCREEN_UV + bend * pixel * 1.06, pixel, level).r;
			seen.g = frosted(SCREEN_UV + bend * pixel, pixel, level).g;
			seen.b = frosted(SCREEN_UV + bend * pixel * 0.94, pixel, level).b;
		}
		// Colours come through richer than they were, and never so bright that words get lost.
		float light = dot(seen, vec3(0.2126, 0.7152, 0.0722));
		seen = max(mix(vec3(light), seen, 1.35), 0.0);
		seen *= mix(1.0, 0.40 / max(light, 0.40), look.x);
		// And never so dark that the glass is a hole: a little of its own colour always shows.
		seen += tint.rgb * 0.30 * look.x * (1.0 - smoothstep(0.0, 0.25, light));
		vec3 colour = mix(seen, tint.rgb, tint.a * mix(1.0, 0.55, steep));

		// The light on it: a thin bright line where the edge looks at the sun, a weaker one on
		// the far side where it leaves again, and a breath of light just inside.
		float line = smoothstep(2.2, 0.4, abs(d + 1.1));
		float facing = dot(n, SUN);
		float shine = line * (0.11 + 0.44 * pow(max(facing, 0.0), 1.6) + 0.22 * pow(max(-facing, 0.0), 2.4));
		shine += 0.09 * away * away * (0.55 + 0.45 * facing);
		// And that of the pointer, which lies on the glass like a lamp under water.
		float near = clamp(1.0 - distance(at, pointer) / 150.0, 0.0, 1.0);
		shine += near * near * (0.05 + 0.30 * line);
		colour += shine * mix(vec3(0.86, 1.0, 0.97), seen + 0.35, 0.35) * all;

		colour += grain(FRAGCOORD.xy) / 160.0;
		COLOR = vec4(max(colour, 0.0) * cover * all, cover * all + shade);
	}
}
