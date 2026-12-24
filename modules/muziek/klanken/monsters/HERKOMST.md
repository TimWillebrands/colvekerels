Every .wav here and `klanken.json` is made by `tools/maak_klanken.py`; change that script, never these files.
From FluidR3_GM (Frank Wen, MIT licence, see `FluidR3-COPYING.txt`), rendered notes, cut, retuned and looped: strijkers, tremolo, cello, viool, contrabas, fluit, hobo, fagot, hoorn, koor, orgel, klokkenspel, speeldoos, klavecimbel, harp, pizzicato, buisklokken, pauken.
Synthesised by the script, no recording in them: stamp, stamp_hard, klap, tik, sis, ketel, zuiger, dreun, ruis_op, ruis_neer, zaagstapel.
Make them again with `python3 tools/maak_klanken.py --check --soundfont PATH/FluidR3_GM.sf2` (needs numpy, scipy and the program `fluidsynth`).
`klanken.json` gives the source, root notes, levels and tuning error of every file.
