extends RefCounted
## Physics layers shared by every module. Part of the seam: change with care.

const WORLD := 1   # static course geometry
const KOLVER := 2  # player bodies
const BODY := 4    # loose rigid bodies: balls, pins
const MOB := 8     # enemies: areas that balls and shots are tested against
