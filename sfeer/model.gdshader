// The material of every Crocotile model (given by sfeer/model_import.gd):
// the nearest-filtered atlas, cut out at alpha_scissor, both sides drawn, in
// Godot's own physically based light, matte like painted wood. Texels of the kit's lamp colour glow amber; a spirit's
// cyan parts and grey body glow zeevonk when spirit_glow/spirit_eye_glow are set.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;
// Matte painted surfaces: a broad, faint sheen, no mirror highlights.
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float specular : hint_range(0.0, 1.0) = 0.3;

group_uniforms lamp;
// Texels within lamp_tolerance (per channel, 0..1) of lamp_color emit
// albedo * lamp_glow: windows and lantern glass.
uniform vec3 lamp_color : source_color = vec3(1.0, 0.722, 0.290);
uniform float lamp_tolerance : hint_range(0.0, 0.2) = 0.04;
uniform float lamp_glow : hint_range(0.0, 8.0) = 3.0;

group_uniforms spirit;
// The grey of a spirit's body gives off a faint inner light of this colour.
uniform vec3 spirit_light : source_color = vec3(0.165, 0.604, 0.580);
uniform float spirit_glow : hint_range(0.0, 4.0) = 0.0;
// Energy of its cyan (zeevonk) parts: eyes, core.
uniform float spirit_eye_glow : hint_range(0.0, 8.0) = 0.0;
group_uniforms;

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// What a spirit gives off at a texel of colour c (sRGB), in linear light.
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

void fragment() {
	vec4 texel = texture(albedo_texture, UV);
	vec3 albedo = texel.rgb * albedo_color.rgb * COLOR.rgb;
	ALBEDO = albedo;
	ALPHA = texel.a * albedo_color.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = roughness;
	SPECULAR = specular;

	vec3 srgb = to_srgb(texel.rgb);
	vec3 off = abs(srgb - to_srgb(lamp_color));
	float lamp = step(max(off.r, max(off.g, off.b)), lamp_tolerance);
	EMISSION = albedo * lamp * lamp_glow;
	if (spirit_glow > 0.0 || spirit_eye_glow > 0.0) {
		EMISSION += spirit_emission(srgb);
	}
}
