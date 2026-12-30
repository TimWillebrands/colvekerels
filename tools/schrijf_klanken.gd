extends SceneTree
## Writes the instruments of the music, modules/muziek/klanken/ID.tres, from
## the list of samples that tools/maak_klanken.slarp made (monsters/klanken.json)
## and the table below. Run it after the samples changed, or to add one:
##
##   godot --headless --path . -s tools/schrijf_klanken.gd                # all
##   godot --headless --path . -s tools/schrijf_klanken.gd -- luit harp   # only these
##
## A fourth field in a row names the instrument whose samples it borrows.
## It replaces every instrument it writes, and with it what was changed in
## the inspector: put a change that must stay in the table too.

const DIR := "res://modules/muziek/klanken/"
## Who plays them (Klank, group Player): how far off the beat in milliseconds, how
## far behind it (what speaks slowly comes in early), how much the hand does to the
## loudness (nothing on an organ or a harpsichord), and how far off the pitch in
## cents. What is not listed is the machine, and exact. The music box is a
## mechanism too, but its pins were set by hand.
const PLAYERS := {
	"strijkers": [11, -25, 0.03, 4], "tremolo": [10, -6, 0.02, 4], "cello": [11, -8, 0.03, 5], "viool": [11, -8, 0.04, 5],
	"contrabas": [9, -2, 0.02, 4], "fluit": [10, -5, 0.03, 5], "hobo": [10, -4, 0.03, 4], "fagot": [10, -2, 0.03, 4],
	"hoorn": [11, -12, 0.03, 5], "blokfluit": [9, -4, 0.01, 6], "koor": [12, -30, 0.02, 6], "orgel": [6, 0, 0, 0],
	"klavecimbel": [8, 0, 0, 0], "speeldoos": [4, 0, 0, 0], "klokkenspel": [9, 0, 0.02, 0], "buisklokken": [9, 0, 0.02, 0],
	"harp": [9, 0, 0.04, 2], "pizzicato": [9, 0, 0.03, 4], "luit": [9, 0, 0.04, 3], "cister": [8, 0, 0.03, 3],
	"scheurgitaar_links": [5, 0, 0.01, 3], "scheurgitaar_rechts": [5, 0, 0.01, 3], "hakgitaar_links": [4, 0, 0.02, 2], "hakgitaar_rechts": [4, 0, 0.02, 2],
	"sologitaar": [8, 3, 0.02, 4], "galmgitaar": [9, 0, 0.02, 3], "zweefgitaar": [10, -30, 0.02, 4], "basgitaar": [5, 3, 0.02, 2],
	"pauken": [7, 0, 0.02, 3], "bastrom": [3, 0, 0.01, 4], "snaartrom": [4, 3, 0.02, 8], "tom": [5, 0, 0.02, 6],
	"hihat": [4, 0, 0.03, 10], "hihat_open": [4, 0, 0.02, 8], "bekken": [5, 0, 0.02, 5], "china": [5, 0, 0.02, 5],
	"ride": [4, 0, 0.03, 6], "tamboerijn": [7, 0, 0.03, 10],
}
const HOUD := 0
const LUS := 1
const EENS := 2

func _init() -> void:
	var list: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "monsters/klanken.json"))
	var table := {
		# classical, looped
		"strijkers": ["Strijkers", LUS, {"attack": 0.16, "release": 0.4, "gain": 0.8, "reverb": 0.5, "voices": 12, "tone": -0.1}],
		"tremolo": ["Strijkers, tremolo", LUS, {"attack": 0.04, "release": 0.25, "gain": 0.7, "reverb": 0.45, "voices": 8}],
		"cello": ["Cello", LUS, {"attack": 0.05, "release": 0.25, "gain": 0.85, "reverb": 0.3, "voices": 4, "pan": 0.4}],
		"viool": ["Viool", LUS, {"attack": 0.05, "release": 0.22, "gain": 0.8, "reverb": 0.4, "voices": 4, "pan": -0.45}],
		"contrabas": ["Contrabas", LUS, {"attack": 0.04, "release": 0.2, "gain": 0.9, "reverb": 0.15, "voices": 3}],
		"fluit": ["Fluit", LUS, {"attack": 0.035, "release": 0.16, "gain": 0.85, "reverb": 0.45, "voices": 3, "pan": -0.3}],
		"hobo": ["Hobo", LUS, {"attack": 0.03, "release": 0.14, "gain": 0.75, "reverb": 0.4, "voices": 3, "pan": 0.3}],
		"fagot": ["Fagot", LUS, {"attack": 0.03, "release": 0.14, "gain": 0.8, "reverb": 0.3, "voices": 3, "pan": 0.5}],
		"hoorn": ["Hoorn", LUS, {"attack": 0.07, "release": 0.3, "gain": 0.8, "reverb": 0.55, "voices": 4, "pan": -0.5}],
		"koor": ["Koor", LUS, {"pan": -0.1, "attack": 0.3, "release": 0.7, "gain": 0.75, "reverb": 0.7, "voices": 8}],
		"orgel": ["Orgel", LUS, {"pan": 0.15, "attack": 0.02, "release": 0.25, "gain": 0.7, "reverb": 0.6, "voices": 8}],
		# classical, struck: the note rings on through its release
		"klokkenspel": ["Klokkenspel", HOUD, {"attack": 0.0, "release": 1.2, "gain": 0.8, "reverb": 0.55, "delay": 0.12, "voices": 8, "pan": 0.45}],
		"speeldoos": ["Speeldoos", HOUD, {"attack": 0.0, "release": 1.0, "gain": 0.85, "reverb": 0.45, "voices": 8, "pan": -0.25}],
		"klavecimbel": ["Klavecimbel", HOUD, {"attack": 0.0, "release": 0.22, "gain": 0.75, "reverb": 0.3, "voices": 10, "pan": 0.3}],
		"harp": ["Harp", HOUD, {"attack": 0.0, "release": 1.1, "gain": 0.85, "reverb": 0.45, "voices": 12, "pan": -0.4}],
		"pizzicato": ["Strijkers, getokkeld", HOUD, {"pan": 0.2, "attack": 0.0, "release": 0.3, "gain": 0.8, "reverb": 0.3, "voices": 8}],
		"buisklokken": ["Buisklokken", HOUD, {"pan": 0.3, "attack": 0.0, "release": 3.0, "gain": 0.8, "reverb": 0.7, "voices": 6}],
		"pauken": ["Pauken", EENS, {"pan": -0.2, "attack": 0.0, "release": 0.4, "gain": 0.9, "reverb": 0.4, "voices": 4}],
		# the lutes of Windeken
		"luit": ["Luit", HOUD, {"attack": 0.0, "release": 0.6, "gain": 0.9, "reverb": 0.4, "voices": 14, "pan": -0.2}],
		"cister": ["Cister", HOUD, {"attack": 0.0, "release": 0.4, "gain": 0.7, "reverb": 0.35, "voices": 12, "pan": 0.45}],
		"blokfluit": ["Blokfluit", LUS, {"attack": 0.03, "release": 0.12, "gain": 0.8, "reverb": 0.5, "voices": 3, "pan": 0.2}],
		# and its band: the heavy guitars twice, one for each ear
		"scheurgitaar_links": ["Scheurgitaar, links", HOUD, {"attack": 0.0, "release": 0.05, "gain": 0.85, "reverb": 0.08, "voices": 3, "pan": -0.85}],
		"scheurgitaar_rechts": ["Scheurgitaar, rechts", HOUD, {"attack": 0.0, "release": 0.05, "gain": 0.85, "reverb": 0.08, "voices": 3, "pan": 0.85}],
		"hakgitaar_links": ["Hakgitaar, links", HOUD, {"attack": 0.0, "release": 0.03, "gain": 0.9, "reverb": 0.05, "voices": 2, "pan": -0.85}],
		"hakgitaar_rechts": ["Hakgitaar, rechts", HOUD, {"attack": 0.0, "release": 0.03, "gain": 0.9, "reverb": 0.05, "voices": 2, "pan": 0.85}],
		"sologitaar": ["Sologitaar", HOUD, {"attack": 0.0, "release": 0.08, "gain": 0.7, "reverb": 0.35, "delay": 0.25, "voices": 6}],
		# the guitars of the Gildehof: others' samples, far off in echo and hall
		"galmgitaar": ["Galmgitaar", HOUD, {"attack": 0.004, "release": 0.9, "gain": 0.72, "reverb": 0.75, "delay": 0.55, "tone": -0.25, "voices": 14, "pan": -0.15}, "cister"],
		"zweefgitaar": ["Zweefgitaar", HOUD, {"attack": 0.45, "release": 0.8, "gain": 0.6, "reverb": 1.1, "delay": 0.5, "cutoff": 0.62, "resonance": 0.1, "tone": -0.3, "voices": 4, "pan": 0.25}, "sologitaar"],
		"basgitaar": ["Basgitaar", HOUD, {"attack": 0.0, "release": 0.06, "gain": 0.75, "reverb": 0.0, "distortion": 0.3, "drive": 0.4, "voices": 2}],
		"bastrom": ["Bastrom", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.85, "reverb": 0.0, "voices": 3}],
		"snaartrom": ["Snaartrom", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.9, "reverb": 0.22, "voices": 4, "pan": 0.05}],
		"tom": ["Toms", EENS, {"attack": 0.0, "release": 0.1, "gain": 0.9, "reverb": 0.2, "voices": 6, "pan": -0.15}],
		"hihat": ["Hihat", EENS, {"attack": 0.0, "release": 0.03, "gain": 0.55, "reverb": 0.08, "voices": 4, "pan": 0.35}],
		"hihat_open": ["Hihat, open", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.5, "reverb": 0.1, "voices": 2, "pan": 0.35}],
		"bekken": ["Bekken", EENS, {"attack": 0.0, "release": 0.3, "gain": 0.6, "reverb": 0.25, "voices": 3, "pan": -0.4}],
		"china": ["China", EENS, {"attack": 0.0, "release": 0.2, "gain": 0.55, "reverb": 0.2, "voices": 3, "pan": 0.5}],
		"ride": ["Ride", EENS, {"attack": 0.0, "release": 0.2, "gain": 0.5, "reverb": 0.15, "voices": 4, "pan": -0.45}],
		"tamboerijn": ["Tamboerijn", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.6, "reverb": 0.3, "voices": 4, "pan": 0.5}],
		# the machine
		"stamp": ["Stamp", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.95, "reverb": 0.0, "pump": 1.0, "voices": 2}],
		"stamp_hard": ["Stamp, hard", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.9, "reverb": 0.05, "pump": 1.0, "voices": 2}],
		"klap": ["Klap", EENS, {"pan": 0.1, "attack": 0.0, "release": 0.05, "gain": 0.8, "reverb": 0.2, "voices": 4}],
		"tik": ["Tik", EENS, {"attack": 0.0, "release": 0.02, "gain": 0.7, "reverb": 0.1, "voices": 4, "pan": 0.55}],
		"sis": ["Sis", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.65, "reverb": 0.1, "voices": 4, "pan": -0.55}],
		"ketel": ["Ketel", EENS, {"attack": 0.0, "release": 0.1, "gain": 0.8, "reverb": 0.35, "voices": 3, "pan": 0.6}],
		"zuiger": ["Zuiger", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.8, "reverb": 0.15, "voices": 3, "pan": -0.6}],
		"dreun": ["Dreun", EENS, {"attack": 0.0, "release": 0.3, "gain": 0.9, "reverb": 0.3, "voices": 2}],
		"ruis_op": ["Ruis, omhoog", EENS, {"attack": 0.0, "release": 0.05, "gain": 0.75, "reverb": 0.3, "voices": 1}],
		"ruis_neer": ["Ruis, omlaag", EENS, {"attack": 0.0, "release": 0.3, "gain": 0.75, "reverb": 0.3, "voices": 1}],
		"zaagstapel": ["Zaagstapel", LUS, {"attack": 0.005, "release": 0.1, "gain": 0.7, "reverb": 0.25, "pump": -0.85,
			"cutoff": 0.6, "resonance": 0.55, "distortion": 0.25, "drive": 0.4, "voices": 8}],
		# the oscillator alone
		"bas": ["Zaagbas", -1, {"osc_mix": 1.0, "osc_shape": 1.0, "attack": 0.004, "decay": 0.12, "sustain": 0.7, "release": 0.06,
			"cutoff": 0.3, "resonance": 0.65, "distortion": 0.6, "drive": 0.55, "gain": 0.7, "reverb": 0.05, "pump": -0.9,
			"voices": 2, "retrigger": true}],
		"sub": ["Onderbas", -1, {"osc_mix": 1.0, "osc_shape": 0.0, "attack": 0.01, "decay": 0.0, "sustain": 1.0, "release": 0.12,
			"gain": 0.75, "reverb": 0.0, "pump": -0.9, "voices": 1, "retrigger": true}],
		"zoemer": ["Zoemer", -1, {"osc_mix": 1.0, "osc_shape": 0.67, "osc_skew": 0.5, "attack": 0.002, "decay": 0.08, "sustain": 0.5,
			"release": 0.05, "cutoff": 0.7, "resonance": 0.6, "crush_depth": 0.35, "crush_rate": 0.5, "gain": 0.5,
			"delay": 0.35, "reverb": 0.2, "pump": -0.6, "pan": 0.45, "voices": 4}],
		"glas": ["Glas", -1, {"pan": -0.3, "osc_mix": 1.0, "osc_shape": 0.15, "attack": 0.5, "decay": 0.0, "sustain": 1.0, "release": 1.8,
			"gain": 0.45, "reverb": 1.2, "voices": 6}],
	}
	var only := OS.get_cmdline_user_args()
	var made := 0
	for id: String in table:
		if not only.is_empty() and not only.has(id):
			continue
		var row: Array = table[id]
		var klank := Klank.new()
		klank.id = StringName(id)
		klank.label = row[0]
		if int(row[1]) >= 0:
			klank.sample_mode = int(row[1])
			var samples: Array = list[row[3] if row.size() > 3 else id]["monsters"]
			samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["midi"]) < int(b["midi"]))
			var roots := PackedInt32Array()
			for sample: Dictionary in samples:
				roots.append(int(sample["midi"]))
			klank.bank = DIR + "monsters/" + str(list[row[3] if row.size() > 3 else id]["bank"])
			if not FileAccess.file_exists(klank.bank):
				printerr("NO BANK ", klank.bank)
				quit(1)
				return
			klank.roots = roots
		var props: Dictionary = row[2]
		for key: String in props:
			if not (key in klank):
				printerr("NO PROPERTY ", key)
				quit(1)
				return
			klank.set(key, props[key])
		if PLAYERS.has(id):
			klank.loose = PLAYERS[id][0]
			klank.behind = PLAYERS[id][1]
			klank.touch = PLAYERS[id][2]
			klank.cents = PLAYERS[id][3]
		var err := ResourceSaver.save(klank, DIR + id + ".tres")
		if err != OK:
			printerr("SAVE FAILED ", id, " ", err)
			quit(1)
			return
		made += 1
	for id: String in list:
		if not table.has(id):
			printerr("no Klank for samples of ", id)
	print("made ", made, " instruments")
	quit(0)
