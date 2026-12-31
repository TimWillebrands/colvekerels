#version 460
#include "common.glsl"
layout(location = 0) flat in uint instance_index;
layout(location = 0) out uvec2 triangle;

void main() { triangle = uvec2(instance_index, uint(pc.a) << 24u | uint(gl_PrimitiveID)); }
