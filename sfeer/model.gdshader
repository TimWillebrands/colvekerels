// The material of every Crocotile model (given by sfeer/model_materiaal.gd):
// painted wood under Godot's own light. The model's pixel atlas is not shown
// as pixels. Each face shows a wash of its tile, a smooth base in which the
// tile's detail lies softened, and only strong lines stay (docs/design.md,
// rule 1). On top: a shade at the model's foot, a slightly different tone per
// flat facet and per placed model, and a soft sheen at grazing angles.
// A texel of the lamp colour in the atlas glows amber. A spirit's cyan parts
// and grey body glow zeevonk when spirit_glow/spirit_eye_glow are set.
//
// Change a default here and every model follows; a material or an instance
// can still set its own.
shader_type spatial;
render_mode cull_disabled;

// The atlas, enlarged tile by tile, with mipmaps; and where its lamps are.
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D lamp_texture : hint_default_black, filter_linear_mipmap, repeat_disable;
// Tiles across and down the atlas.
uniform vec2 tiles = vec2(8.0);
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;
// Matte painted surfaces: a broad, faint sheen, no mirror highlights.
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float specular : hint_range(0.0, 1.0) = 0.3;

group_uniforms wash;
// How much of a face is the smooth base of its tile: 0 shows all detail, 1
// only the base.
uniform float wash : hint_range(0.0, 1.0) = 0.7;
// How soft the detail is that remains: each step halves its sharpness.
uniform float softness : hint_range(0.0, 3.0) = 1.25;
// Colour fields across one tile in the base: 1 is one flat tone per tile.
// More than 1 shows where one tile ends and the same tile begins again.
uniform float wash_cells : hint_range(1.0, 8.0) = 1.0;
// How much of a strong line (a pane's bar, an eye, a letter) stays whole
// where the wash would fade it.
uniform float keep_lines : hint_range(0.0, 1.0) = 0.8;
// How round the edge of a cut-out is (leaves, a fence's gaps): 0 follows the
// atlas pixels, each step rounds their corners further. Above 2.5 a part one
// atlas pixel wide starts to break up.
uniform float cut_softness : hint_range(0.0, 3.0) = 1.75;

group_uniforms paint;
// How much darker a model is at its foot than higher up.
uniform float foot_shade : hint_range(0.0, 0.6) = 0.16;
// How far the tone of one flat facet may lie from the next.
uniform float facet_variation : hint_range(0.0, 0.3) = 0.05;
// Soft light along edges seen at a grazing angle, like matte paint.
uniform float sheen : hint_range(0.0, 1.0) = 0.25;
// Metres from one blotch of the brush to the next.
uniform float brush_size : hint_range(0.5, 12.0) = 3.5;
// How far tone drifts with the place: from one placed model to the next and,
// over brush_size metres, across its faces, so that a wall of one tile is
// not one flat colour. For things that stand still: the Model piece and
// Strooisel set it. It follows the world, so on something that moves the
// paint would swim.
instance uniform float variation : hint_range(0.0, 0.3) = 0.0;

group_uniforms lamp;
// Lamp texels emit lamp_color * lamp_glow: windows and lantern glass.
uniform vec3 lamp_color : source_color = vec3(1.0, 0.722, 0.290);
uniform float lamp_glow : hint_range(0.0, 8.0) = 3.0;

group_uniforms spirit;
// The grey of a spirit's body gives off a faint inner light of this colour.
uniform vec3 spirit_light : source_color = vec3(0.165, 0.604, 0.580);
uniform float spirit_glow : hint_range(0.0, 4.0) = 0.0;
// Energy of its cyan (zeevonk) parts: eyes, core.
uniform float spirit_eye_glow : hint_range(0.0, 8.0) = 0.0;
group_uniforms;

// The atlas rectangle of this face: its corners in UV.
varying flat vec4 face_rect;
// 0 at the model's foot to 1 higher up, and one number per flat facet.
varying vec2 face_extra;
varying flat vec3 place_tone;
varying vec3 world_place;

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Smooth noise, 0 to 1, one blotch per unit.
float blotch(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x),
				mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x),
				mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
			f.z);
}

// What a spirit gives off at a surface of colour c (sRGB), in linear light.
vec3 spirit_emission(vec3 c) {
	float top = max(spirit_eye_glow, spirit_glow);
	float rest = spirit_glow / top;
	// Zeevonk: bright, and much more green-blue than red.
	float cyan = clamp((min(c.g, c.b) - c.r - 0.12) / 0.2, 0.0, 1.0);
	cyan *= clamp((max(c.g, c.b) - 0.4) / 0.25, 0.0, 1.0);
	// The rest gives off a faint zeevonk inner light, so the body reads as a
	// spirit from afar; saturated parts (a stolen cheese, red wax) keep their
	// own colour.
	float grey = 1.0 - clamp((max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b))) * 2.5, 0.0, 1.0);
	float luminance = dot(c, vec3(0.2126, 0.7152, 0.0722));
	vec3 inner = to_srgb(spirit_light) * ((0.35 + luminance) * grey * rest);
	vec3 body = clamp(inner + c * (rest * (1.0 - grey) * 0.5), 0.0, 1.0);
	return to_linear(mix(body, c, cyan)) * top;
}

// One tile of `picture` at mip level `level`, never past the tile's edge:
// the sample stays half a texel of that level inside the face's rectangle.
vec4 in_tile(sampler2D picture, vec2 uv, vec4 rect, float level, vec2 size) {
	vec2 margin = min(0.5 * exp2(ceil(level)) / size, (rect.zw - rect.xy) * 0.5);
	return textureLod(picture, clamp(uv, rect.xy + margin, rect.zw - margin), level);
}

void vertex() {
	face_rect = CUSTOM0;
	face_extra = UV2;
	// One tone per placed model, from where it stands.
	vec3 place = floor(MODEL_MATRIX[3].xyz * 2.0) + float(INSTANCE_ID) * 0.37;
	float value = hash(place) - 0.5;
	float warmth = hash(place + 7.3) - 0.5;
	place_tone = (1.0 + value * 2.0 * variation) * (1.0 + vec3(1.0, 0.1, -1.0) * warmth * variation);
	world_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 size = vec2(textureSize(albedo_texture, 0));
	vec2 per_tile = size / tiles;
	// A mesh that brought no rectangle: the tile this fragment is in.
	vec4 rect = face_rect;
	if (rect.z <= rect.x || rect.w <= rect.y) {
		rect.xy = floor(UV * tiles) / tiles;
		rect.zw = rect.xy + 1.0 / tiles;
	}
	// The mip level the screen asks for, taken from the unbroken UV.
	vec2 dx = dFdx(UV * size);
	vec2 dy = dFdy(UV * size);
	float top = log2(min(per_tile.x, per_tile.y));
	float seen = clamp(0.5 * log2(max(dot(dx, dx), dot(dy, dy))), 0.0, top);

	float fine = min(max(seen, softness), top);
	float broad = max(seen, top - log2(wash_cells));
	vec4 detail = in_tile(albedo_texture, UV, rect, fine, size);
	vec3 base = in_tile(albedo_texture, UV, rect, broad, size).rgb;
	// A shape of two texels or more still stands out from the base when it is
	// blurred; single-texel noise does not. Only shapes are kept whole.
	vec3 shape = in_tile(albedo_texture, UV, rect, min(max(fine, 2.0) + 1.0, top), size).rgb;
	float line = smoothstep(0.03, 0.12, distance(sqrt(shape), sqrt(base))) * keep_lines;
	vec3 colour = mix(detail.rgb, base, wash * (1.0 - line));

	vec3 albedo = colour * albedo_color.rgb * COLOR.rgb;
	albedo *= mix(1.0 - foot_shade, 1.0, smoothstep(0.0, 1.0, face_extra.x));
	albedo *= 1.0 + (face_extra.y - 0.5) * 2.0 * facet_variation;
	albedo *= place_tone;
	if (variation > 0.0) {
		vec3 at = world_place / brush_size;
		float drift = blotch(at) * 0.65 + blotch(at * 2.3 + 11.0) * 0.35 - 0.5;
		albedo *= 1.0 + drift * 2.0 * variation;
	}
	ALBEDO = albedo;
	// The cut-out keeps its own softness at any distance, so that a thin part
	// does not fade away from afar.
	float cover = in_tile(albedo_texture, UV, rect, min(cut_softness, top), size).a;
	ALPHA = cover * albedo_color.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	RIM = sheen;
	RIM_TINT = 0.7;

	float lamp = in_tile(lamp_texture, UV, rect, fine, size).r;
	EMISSION = lamp_color * lamp * lamp_glow;
	if (spirit_glow > 0.0 || spirit_eye_glow > 0.0) {
		EMISSION += spirit_emission(to_srgb(colour));
	}
}
