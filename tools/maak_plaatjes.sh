#!/usr/bin/env bash
# Renders every picture in modellen/plaatjes/ again, each the way it was
# made. Run it after the look of the models changes (sfeer/model.gdshader,
# sfeer/model_materiaal.gd) or after publishing a model that has a picture:
#
#   tools/maak_plaatjes.sh            # all of them
#   tools/maak_plaatjes.sh kaas duit  # only these
#
# A new picture gets a line here, so that it can be made again.
# GODOT is the Godot binary (default: godot). It draws on a virtual screen
# (tools/met_scherm.sh).
set -euo pipefail

cd "$(dirname "$0")/.."
ONLY=" $* "

# NAME [VAR=VALUE ...] [-- PART ...]: the arguments of tools/maak_plaatje.sh.
picture() {
	local name="$1"
	shift
	if [[ "$ONLY" != "  " && "$ONLY" != *" $name "* ]]; then
		return
	fi
	local settings=()
	while [[ $# -gt 0 && "$1" != "--" ]]; do
		settings+=("$1")
		shift
	done
	[[ $# -gt 0 ]] && shift
	env "${settings[@]}" tools/maak_plaatje.sh "$name" "$@" >/dev/null
	echo "-> modellen/plaatjes/$name.png"
}

# What you pick up, strike at and lose.
picture duit
picture kaas
picture geest_bullebak
picture geest_dwaallicht
picture geest_kaasdief
for spirit in nekker aardman weerwolf witwief mare drenkeling nest; do
	picture "geest_$spirit"
done
picture geest_schipper PITCH=6   # any higher and the hat hides the face

# Hats.
for hat in bloempot kaasbol kachelpijp klomp molen puntmuts steelpan theepot; do
	picture "hoed_$hat"
done

# Towers: a base with its head.
picture pijltoren -- pijltoren pijltoren_kop@0,3.6,0
picture ijspegeltoren -- ijspegeltoren ijspegeltoren_kop@0,4.0,0
picture windmolen -- windmolen windmolen_wieken@0,4.2,1.35,20

picture vuurbaak
picture donderbus -- donderbus donderbus_kop@0,1.84,0
picture blijde -- blijde blijde_kop@0,0.56,0 blijde_arm@0,2.86,0
picture weerlicht -- weerlicht weerlicht_kop@0,4.4,0
picture kolfmolen -- kolfmolen kolfmolen_kop@0,2.6,0 kolfmolen_kolf@1.28,2.7,0
picture voorraadschuur
picture aardmansgat -- aardmansgat aardmansgat_gast@0,0,1.12

# Pieces to build out with.
for piece in glijbaan glijbaan_aanloop glijbaan_afdaling glijbaan_bocht ladder springplank tokkelpaal vlonder; do
	picture "$piece"
done
# Seen from its foot, so that the treads show.
picture trap YAW=215

# The classes: a doll whose player took its class's whole arm of the web; the
# Ratelaar, who has no arm, what lies around its start.
declare -A ARM=(
	[mepper]=smidsvuur,zware_kop,eelt,volle_zwaai,hete_adem,overdruk,stoommoker
	[bezweerder]=lopend_vuurtje,zwavelstok,heet_hangijzer,elmsvuur,wolfsuur,horen_en_zien,wilde_jacht
	[hardrijder]=trippen,wijde_streek,slootjespringer,fierljepper,wadloper,lange_halen,zevenmijls
	[foerier]=loopjongen,volle_kruik,dienblad,handje_helpen,fooienpot,vaste_klant,rondje_van_de_zaak
	[bouwkundige]=lichte_planken,vlonderwerk,diepe_zakken,lange_arm,reservedelen,olie,noodrantsoen
	[ratelaar]=smidsvuur,zware_kop,eelt,volle_zwaai,hoge_kijk,steigerbouw,aambeeld,losse_pols
)
for class in mepper bezweerder hardrijder foerier bouwkundige ratelaar; do
	picture "kolver_$class" "NODES=${ARM[$class]}" FACE=8 ZOOM=1.75 LOOK=0.7 YAW=28 PITCH=10 -- "res://modules/kolvers/figuren/$class.tscn"
done
