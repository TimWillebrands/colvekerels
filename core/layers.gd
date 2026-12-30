extends RefCounted
## The layers that `ctx.physics` knows. Part of the seam: change with care.

const WORLD := 1   # what is solid: every StaticBody3D on this layer
const KOLVER := 2  # whoever walks
