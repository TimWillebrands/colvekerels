// The material of every Crocotile model (given by sfeer/model_materiaal.gd):
// grim painted timber, brick and stone, in texels you can see but not count
// (docs/design.md, rule 1), under Godot's own light. The importer has turned
// each 16-pixel tile of the atlas into fine paint, 64 texels to the metre, and
// made a relief of it; this shader shows that paint unfiltered and lets every
// lamp rake over the relief, so a wall of planks has grooves in firelight.
// On top: damp that creeps up from the model's foot, a slightly different tone
// per flat facet and per placed model, and a wet sheen on what faces the sky.
// A texel of the lamp colour in the atlas glows amber. A spirit's cyan parts
// and grey body glow zeevonk when spirit_glow/spirit_eye_glow are set.
//
// Change a default here and every model follows; a material or an instance
// can still set its own.
shader_type spatial;
render_mode cull_disabled;

// The paint, the relief (normal in RG, cavity in B, wear in A) and the lamps.
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D relief_texture : hint_default_white, filter_nearest_mipmap, repeat_disable;
uniform sampler2D lamp_texture : hint_default_black, filter_nearest_mipmap, repeat_disable;
// Tiles across and down the atlas.
uniform vec2 tiles = vec2(8.0);
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;

group_uniforms surface;
// How deep the grooves and the grain stand under a light: 0 is flat paint.
uniform float relief : hint_range(0.0, 3.0) = 1.1;
// How much darker a groove is painted, and how much lighter a worn edge.
uniform float cavity : hint_range(0.0, 1.0) = 0.55;
uniform float roughness : hint_range(0.0, 1.0) = 0.82;
uniform float specular : hint_range(0.0, 1.0) = 0.35;
// Rain: how much smoother a face that looks at the sky is than a wall.
uniform float wet : hint_range(0.0, 1.0) = 0.35;

group_uniforms grade;
// The paint of every model, before the light: how dark and how grey it lies.
// The world is dim and a little drained, so fire and zeevonk carry the picture.
uniform float value : hint_range(0.2, 1.5) = 0.78;
uniform float saturation : hint_range(0.0, 1.5) = 0.82;

group_uniforms paint;
// Damp at a model's foot: how much darker, and the colour it stains towards.
uniform float foot_shade : hint_range(0.0, 0.8) = 0.34;
uniform vec3 damp_colour : source_color = vec3(0.16, 0.19, 0.13);
uniform float damp_stain : hint_range(0.0, 1.0) = 0.3;
// How far the tone of one flat facet may lie from the next.
uniform float facet_variation : hint_range(0.0, 0.3) = 0.07;
// Metres from one blotch of weather to the next.
uniform float brush_size : hint_range(0.5, 12.0) = 3.5;
// How far tone drifts with the place: from one placed model to the next and,
// over brush_size metres, across its faces, so that a wall of one tile is
// not one flat colour. For things that stand still: the Model piece and
// Strooisel set it. It follows the world, so on something that moves the
// paint would swim.
instance uniform float variation : hint_range(0.0, 0.3) = 0.0;

// How limp it is in the wind of the hour: metres sideways for each metre up when
// it blows 10 m/s. The importer sets it for plants. Only the lantern moves them.
uniform float sway : hint_range(0.0, 1.0) = 0.0;
// How much of the light that falls on the back of a leaf shines through it; the wood
// of a plant lets none through. Only the lantern shows it, as with sway.
uniform float thin : hint_range(0.0, 1.0) = 0.0;

group_uniforms lamp;
// Lamp texels emit lamp_color * lamp_glow: windows and lantern glass.
uniform vec3 lamp_color : source_color = vec3(1.0, 0.722, 0.290);
uniform float lamp_glow : hint_range(0.0, 8.0) = 3.4;
// How much a lamp wavers, as a flame behind glass does.
uniform float lamp_flicker : hint_range(0.0, 1.0) = 0.22;
// Metres deep of the room behind the lamp texels: they are panes then, and you look
// into a room with a candle in it. 0 is a flame or the glass of a lantern, which glows by
// itself. The importer sets it for houses. Only the lantern shows it, as with sway.
uniform float room : hint_range(0.0, 6.0) = 0.0;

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
varying flat float place_seed;
varying vec3 world_place;
varying vec3 world_normal;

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
	float tone = hash(place) - 0.5;
	float warmth = hash(place + 7.3) - 0.5;
	place_tone = (1.0 + tone * 2.0 * variation) * (1.0 + vec3(1.0, 0.1, -1.0) * warmth * variation);
	place_seed = hash(place + 3.1);
	world_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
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

	vec4 paint = in_tile(albedo_texture, UV, rect, seen, size);
	vec4 shape = in_tile(relief_texture, UV, rect, seen, size);
	vec3 colour = paint.rgb;
	// Grooves lie in their own shade and worn edges catch a little light,
	// whatever lamp is near: the part of the relief that is painted on.
	colour *= 1.0 + (shape.b - 0.5) * 2.0 * cavity;

	float grey = dot(colour, vec3(0.2126, 0.7152, 0.0722));
	vec3 albedo = mix(vec3(grey), colour, saturation) * value;
	albedo *= albedo_color.rgb * COLOR.rgb;
	// Damp creeps up from the ground, higher in one place than the next.
	float ragged = hash(vec3(floor(UV * size * 0.25), 1.0)) * 0.25 + shape.b * 0.3;
	float dry = smoothstep(0.0, 1.0, face_extra.x * (0.8 + ragged));
	albedo = mix(mix(albedo, damp_colour * grey * 2.0, damp_stain) * (1.0 - foot_shade), albedo, dry);
	albedo *= 1.0 + (face_extra.y - 0.5) * 2.0 * facet_variation;
	albedo *= place_tone;
	if (variation > 0.0) {
		vec3 at = world_place / brush_size;
		float drift = blotch(at) * 0.65 + blotch(at * 2.3 + 11.0) * 0.35 - 0.5;
		albedo *= 1.0 + drift * 2.0 * variation;
	}
	ALBEDO = albedo;
	ALPHA = paint.a * albedo_color.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;

	// The relief under the light, in the frame of this face's own UV, so a
	// tile that is turned or mirrored still has its grooves the right way in.
	vec2 slope = (shape.rg * 2.0 - 1.0) * relief * (1.0 - smoothstep(top - 3.0, top - 1.0, seen));
	vec3 flat_normal = normalize(NORMAL);
	vec3 px = dFdx(VERTEX);
	vec3 py = dFdy(VERTEX);
	vec2 ux = dFdx(UV);
	vec2 uy = dFdy(UV);
	vec3 across = cross(py, flat_normal);
	vec3 along = cross(flat_normal, px);
	vec3 tangent = across * ux.x + along * uy.x;
	vec3 bitangent = across * ux.y + along * uy.y;
	float longest = max(dot(tangent, tangent), dot(bitangent, bitangent));
	if (longest > 0.0) {
		float scale = inversesqrt(longest);
		NORMAL = normalize(flat_normal + (tangent * slope.x + bitangent * slope.y) * scale);
	}

	// What faces the sky is wet; grooves hold no shine.
	float up = smoothstep(0.35, 0.95, world_normal.y);
	ROUGHNESS = clamp(roughness - wet * up * (0.25 + 0.5 * shape.a) + (0.5 - shape.b) * 0.3, 0.05, 1.0);
	SPECULAR = specular;

	float lamp = in_tile(lamp_texture, UV, rect, seen, size).r;
	float waver = 1.0 - lamp_flicker * (0.5 + 0.5 * sin(TIME * 9.0 + place_seed * 40.0) * sin(TIME * 13.7 + place_seed * 17.0));
	EMISSION = lamp_color * lamp * lamp_glow * waver;
	if (spirit_glow > 0.0 || spirit_eye_glow > 0.0) {
		EMISSION += spirit_emission(to_srgb(colour));
	}
}
