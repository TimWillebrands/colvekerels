extends RefCounted
## The colours of the toolkit in slarp/ui/, by the names in slarp/ui/colours.slarp.
## They are those of Pond, the desktop of Slarp OS: slarpos/apps/pond/colours.slarp
## in the slarp repository.
## The game itself has another palette, that of docs/design.md.

const DEEP := Color("04222a")      # behind text that you can change
const WATER := Color("07313a")     # what the panes lie in
const WAVE := Color("0e434e")      # the scales on it, and thin lines
const SUNK := Color("0b3943")      # a pane
const SURFACE := Color("10505b")   # the pane or the part that you are in
const RAISED := Color("176572")    # what lies above the rest: a button, a list
const INK := Color("edf5ec")
const SOFT := Color("92bdbc")
const FAINT := Color("3f7b85")
const KOI := Color("ff8257")       # where you change something
const GOLD := Color("f5cc62")      # what you hold, and the keys
const LILY := Color("a3e0a2")      # what does something
const SKY := Color("93d9ec")       # a word from a list
const PETAL := Color("f7bccb")
const HELD := Color("2c7f8c")      # what is chosen
const DARK := Color("06262e")      # text on a bright colour
const ROW := Color("175b66")       # what lies under the pointer

# To tell people, or anything else, apart.
const ONE := KOI
const TWO := SKY
const THREE := LILY
const FOUR := PETAL
const FIVE := GOLD
const SIX := SOFT
