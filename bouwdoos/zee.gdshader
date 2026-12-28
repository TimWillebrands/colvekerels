// The sea on a stormy night: bouwdoos/water.gdshader with zeevonk, the cold
// light of the sea, in the tops of its waves. Keep the rest the same as there.
// Calm water as a low-poly sheet under modern light. The surface is a lattice
// of flat triangles in world space whose corners bob a few centimetres; each
// triangle has one normal. It mirrors the scene by marching the reflected ray
// over the screen, shows the bed through shallow water and fades into the bank.
// Godot's own specular lets the sun and the lamps flash on single facets.
shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.173, 0.373, 0.525);
uniform vec3 shallow : source_color = vec3(0.247, 0.498, 0.651);
uniform vec3 shore_light : source_color = vec3(0.435, 0.69, 0.812);
uniform float clear_depth = 1.6;
uniform float facet_size = 1.2;
uniform float wave_height = 0.08;
uniform vec2 flow = vec2(0.0, 0.15);
// The light in the tops of the waves, and the share of them that has it.
uniform vec3 zeevonk : source_color = vec3(0.31, 0.839, 0.784);
uniform float zeevonk_strength = 0.9;
uniform float zeevonk_share : hint_range(0.0, 1.0) = 0.35;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

const int MARCH_STEPS = 28;
const int REFINE_STEPS = 5;
const float F0 = 0.04;
// Rougher than still water: the wind breaks the moon up into a wide path.
const float ROUGH = 0.28;
// The part of the light that the water itself scatters back; low, so it reads dark and glassy.
const float SCATTER = 0.15;
const float SKEW = 0.36602540378; // (sqrt(3) - 1) / 2
const float UNSKEW = 0.2113248654; // (3 - sqrt(3)) / 6

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Height of one lattice corner: a slow swell running with the flow plus each
// corner bobbing on its own.
float corner_height(vec2 corner, vec2 at) {
	float speed = length(flow);
	vec2 dir = speed > 0.0001 ? flow / speed : vec2(0.0, 1.0);
	float k = 6.2831853 / (facet_size * 3.1);
	float swell = sin(dot(at, dir) * k - TIME * speed * k + hash(corner) * 1.7);
	float bob = sin(TIME * 0.9 + hash(corner + 17.0) * 6.2831853);
	return wave_height * (0.6 * swell + 0.4 * bob);
}

// The triangle of the lattice that holds `p` (world xz): its three corners in
// world xz, their heights, and the height of `p` inside it.
void facet(vec2 p, out vec3 a, out vec3 b, out vec3 c, out float h) {
	vec2 q = p / facet_size;
	vec2 cell = floor(q + (q.x + q.y) * SKEW);
	vec2 inner = q - (cell - (cell.x + cell.y) * UNSKEW);
	vec2 step1 = inner.x > inner.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	vec2 ca = cell;
	vec2 cb = cell + step1;
	vec2 cc = cell + 1.0;
	vec2 wa = (ca - (ca.x + ca.y) * UNSKEW) * facet_size;
	vec2 wb = (cb - (cb.x + cb.y) * UNSKEW) * facet_size;
	vec2 wc = (cc - (cc.x + cc.y) * UNSKEW) * facet_size;
	a = vec3(wa.x, corner_height(ca, wa), wa.y);
	b = vec3(wb.x, corner_height(cb, wb), wb.y);
	c = vec3(wc.x, corner_height(cc, wc), wc.y);
	vec2 v0 = wb - wa;
	vec2 v1 = wc - wa;
	vec2 v2 = p - wa;
	float den = v0.x * v1.y - v1.x * v0.y;
	float u = (v2.x * v1.y - v1.x * v2.y) / den;
	float v = (v0.x * v2.y - v2.x * v0.y) / den;
	h = a.y + u * (b.y - a.y) + v * (c.y - a.y);
}

vec3 view_at(vec2 uv, float raw, mat4 inv_projection) {
	vec4 p = inv_projection * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return p.xyz / p.w;
}

// Marches the reflected ray over the depth buffer. Returns the screen spot it
// hits in xy and how much to trust it in z (0 where it left the screen or
// met nothing).
vec3 march(vec3 origin, vec3 dir, mat4 projection, mat4 inv_projection) {
	float len = 0.15;
	vec3 prev = origin;
	vec3 p = origin;
	for (int i = 0; i < MARCH_STEPS; i++) {
		prev = p;
		p += dir * len;
		vec4 clip = projection * vec4(p, 1.0);
		if (clip.w <= 0.0) {
			break;
		}
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			break;
		}
		float scene_z = view_at(uv, textureLod(depth_texture, uv, 0.0).r, inv_projection).z;
		float gap = scene_z - p.z;
		if (gap > 0.0 && gap < len * 2.0 + 0.2) {
			vec3 lo = prev;
			vec3 hi = p;
			for (int j = 0; j < REFINE_STEPS; j++) {
				vec3 mid = (lo + hi) * 0.5;
				vec4 mc = projection * vec4(mid, 1.0);
				vec2 muv = mc.xy / mc.w * 0.5 + 0.5;
				float mz = view_at(muv, textureLod(depth_texture, muv, 0.0).r, inv_projection).z;
				if (mz > mid.z) {
					hi = mid;
				} else {
					lo = mid;
				}
			}
			vec4 hc = projection * vec4(hi, 1.0);
			vec2 huv = hc.xy / hc.w * 0.5 + 0.5;
			vec2 edge = smoothstep(0.0, 0.1, huv) * smoothstep(1.0, 0.9, huv);
			float trust = edge.x * edge.y;
			trust *= 1.0 - smoothstep(0.6, 1.0, float(i) / float(MARCH_STEPS));
			trust *= 1.0 - smoothstep(0.2, 0.7, dir.z);
			return vec3(huv, trust);
		}
		len *= 1.17;
	}
	return vec3(0.0);
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;

	vec3 a;
	vec3 b;
	vec3 c;
	float h;
	facet(world.xz, a, b, c, h);
	vec3 n = normalize(cross(c - a, b - a));
	n *= sign(n.y);
	// Far away a facet is smaller than a pixel; let it settle flat there
	// instead of shimmering.
	float facets_per_pixel = length(fwidth(world.xz)) / facet_size;
	float settled = smoothstep(0.08, 0.35, facets_per_pixel);
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), settled));
	vec3 normal = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// What lies behind the surface straight through, and how much water.
	float raw = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec3 behind = view_at(SCREEN_UV, raw, INV_PROJECTION_MATRIX);
	float bed_y = (INV_VIEW_MATRIX * vec4(behind, 1.0)).y;
	float column = max(world.y + h - bed_y, 0.0);

	// The bed, bent a little by the facet.
	vec3 flat_normal = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec2 bend = (normal - flat_normal).xy * 0.8 * smoothstep(0.0, 0.5, column);
	vec2 uv = SCREEN_UV - bend;
	float raw_bent = textureLod(depth_texture, uv, 0.0).r;
	vec3 behind_bent = view_at(uv, raw_bent, INV_PROJECTION_MATRIX);
	if (behind_bent.z > VERTEX.z) {
		uv = SCREEN_UV;
		behind_bent = behind;
	}
	float path = max(VERTEX.z - behind_bent.z, 0.0);
	float through = exp(-path / clear_depth);
	vec3 bed = textureLod(screen_texture, uv, 0.0).rgb * mix(vec3(1.0), shallow * 1.6, 0.5);

	// The scene mirrored, broken into shards by the facets.
	vec3 view_dir = normalize(VERTEX);
	vec3 reflected = reflect(view_dir, normal);
	vec3 hit = march(VERTEX, reflected, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	vec3 mirrored = textureLod(screen_texture, hit.xy, 0.0).rgb;
	float fresnel = F0 + (1.0 - F0) * pow(1.0 - clamp(dot(normal, -view_dir), 0.0, 1.0), 5.0);

	// A thin calm line of light where the water meets the bank.
	float line = smoothstep(0.0, 0.025, column) * (1.0 - smoothstep(0.04, 0.11, column));
	vec3 body = mix(deep, shallow, exp(-column / clear_depth));

	ALBEDO = mix(body * SCATTER * (1.0 - through), shore_light, line * 0.7);
	EMISSION = bed * through * (1.0 - fresnel) + mirrored * fresnel * hit.z;
	// Only the highest corners of the swell burn, in long torn streaks that
	// run along with it, in the texels of the rest of the world.
	vec2 texel = floor(world.xz * 16.0) / 16.0;
	float speed = max(length(flow), 0.0001);
	vec2 dir = flow / speed;
	vec2 streak = vec2(dot(texel, dir) * 0.55 - TIME * speed * 0.55, dot(texel, vec2(-dir.y, dir.x)) * 0.13);
	vec2 cell = floor(streak);
	vec2 inside = fract(streak);
	float lit = step(hash(cell + 3.1), zeevonk_share);
	float torn = mix(hash(floor(texel * 5.0) + 0.5), hash(texel * 16.0 + 7.5), 0.62);
	float crest = smoothstep(0.25, 0.0, abs(inside.x - 0.5 - 0.22 * sin(inside.y * 6.28 + hash(cell) * 6.28)))
			* smoothstep(0.0, 0.3, inside.y) * smoothstep(1.0, 0.7, inside.y);
	crest *= step(0.47, torn) * (0.4 + 0.6 * smoothstep(-0.3, 0.8, h / max(wave_height, 0.001)));
	EMISSION += zeevonk * zeevonk_strength * lit * crest * smoothstep(0.05, 0.5, column);
	// Where the march found the scene it is the reflection; elsewhere Godot
	// mirrors the sky and lets the lights flash on the facets.
	// The swell that settled is still there: it spreads the moon over the water
	// in a wide dim path. As a flat mirror it would burn a hole in the picture.
	float spread = smoothstep(0.02, 0.2, facets_per_pixel);
	SPECULAR = mix(0.22, 0.11, spread) * (1.0 - hit.z);
	ROUGHNESS = mix(ROUGH, 0.46, spread);
	METALLIC = 0.0;
	NORMAL = normal;
	ALPHA = smoothstep(0.0, 0.03, column);
}
