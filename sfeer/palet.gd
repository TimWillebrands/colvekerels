extends RefCounted
## The colours of the game, as in the "Palette" tables of docs/design.md.
## Take a colour from here before you invent one:
##
##   const Palet = preload("res://sfeer/palet.gd")
##   light.light_color = Palet.BARNSTEEN
##
## An exported colour that starts as one of these keeps it as its default, so
## a level can still change it in the inspector. tools/keur_stijl.slarp fails
## when this file and the tables differ; change both together.

# Veenbruin
const VEEN := Color("5a4a36")
const EIK := Color("6b4a2f")
const TEER := Color("2e2622")
const ROET := Color("17130f")
# Baksteenrood
const BAKSTEEN := Color("a2523c")
const DAKPAN := Color("b8603f")
const ROEST := Color("7a3b22")
# Dakzwart
const LEI := Color("414a5a")
const KEI := Color("8d8a80")
# Kalkwit
const PLEISTER := Color("e6dcc3")
const PERKAMENT := Color("f4ecd6")
const BEEN := Color("cfc6a8")
# Poldergroen
const WEI := Color("6a9a3c")
const MOS := Color("3f6e33")
const HOOI := Color("c9a24e")
const GAL := Color("7d8f2e")
# Waterblauw
const SLOOT := Color("2c5f86")
const NACHTBLAUW := Color("1b2440")
const SCHEMERPAARS := Color("5d4a78")
const OCHTENDGRIJS := Color("b8c4d0")
const MAAN := Color("9db4d8")
# Barnsteen: every friendly light. A texel of BARNSTEEN in a model's atlas glows.
const BARNSTEEN := Color("ffb84a")
const VLAM := Color("ffe2a0")
const KAASGEEL := Color("f2c230")
# Zeevonk: every spirit light.
const ZEEVONK := Color("4fd6c8")
const DIEP_ZEEVONK := Color("2a9a94")

# People and paper
const INKT := Color("2b2118")
const SEPIA := Color("5a3d28")
const LAKROOD := Color("9e2620")
const MEPPER := Color("b5482f")
const BOUWKUNDIGE := Color("2f6fb5")
const HARDRIJDER := Color("2c8978")
const BEZWEERDER := Color("6b4a8c")
const FOERIER := Color("c08a2e")
const RATELAAR := Color("7f9a34")
