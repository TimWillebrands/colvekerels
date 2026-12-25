shader_type canvas_item;
// The ink of the score. What the quill has not reached is thin, as if it is
// only sketched; what goes under the margin on the left fades away. The ink
// lies unevenly in the paper.

// All in pixels of the canvas.
uniform float nib = 100000.0;
uniform float left = 0.0;
uniform float fade : hint_range(1.0, 400.0) = 70.0;
uniform float sketched : hint_range(0.0, 1.0) = 0.32;
uniform float uneven : hint_range(0.0, 1.0) = 0.25;

varying vec2 at;
varying vec2 on_paper;

void vertex() {
	on_paper = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float grain(vec2 p) {
	return fract(sin(dot(floor(p), vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float written = mix(sketched, 1.0, smoothstep(6.0, -4.0, at.x - nib));
	COLOR.a *= written * smoothstep(left, left + fade, at.x);
	COLOR.a *= 1.0 - uneven * grain(on_paper * 0.7);
}
