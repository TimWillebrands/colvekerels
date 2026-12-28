#!/usr/bin/env bash
# Renders every picture in modellen/plaatjes/ again, each the way it was
# made. Run it after the look of the models changes (sfeer/model.gdshader,
# sfeer/model_materiaal.gd) or after publishing a model that has a picture:
#
#   tools/maak_plaatjes.sh            # all of them
#   tools/maak_plaatjes.sh kaas duit  # only these
#
# A new picture gets a line here, so that it can be made again.
# GODOT is the Godot binary (default: godot). Needs xvfb-run.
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

# Hats.
for hat in bloempot kaasbol kachelpijp klomp molen puntmuts steelpan theepot; do
	picture "hoed_$hat"
done

# Towers: a base with its head.
picture pijltoren -- pijltoren pijltoren_kop@0,3.6,0
picture ijspegeltoren -- ijspegeltoren ijspegeltoren_kop@0,4.0,0
picture windmolen -- windmolen windmolen_wieken@0,4.2,1.35,20

# Pieces to build out with.
for piece in glijbaan glijbaan_aanloop glijbaan_afdaling glijbaan_bocht ladder springplank tokkelpaal vlonder; do
	picture "$piece"
done
# Seen from its foot, so that the treads show.
picture trap YAW=215

# The classes: a doll whose player took its class's whole arm of the web; the
# Ratelaar, who has no arm, what lies around its start.
declare -A ARM=(
	[mepper]=vaste_hand,aanloop,smidsvuur,zware_kop,dwars_erdoor,stoommoker,plof,kanonskogel,losse_pols,volle_zwaai
	[bouwkundige]=vlijt,eelt,lichte_planken,scherp_gesteld,hoge_kijk,meesterhand,zuinig,koopmansgeest,vlonderwerk,lange_arm
	[hardrijder]=rappe_benen,raapnet,kruitzak,wijde_streek,klompen_uit,elfstedenbenen,gesmeerde_katrol,kermisvlucht,trippen,wadloper
	[ratelaar]=strakke_pols,vlugge_vingers,hamerslag,aambeeld,geschutgieterij,smidsvuur,vaste_hand,losse_pols,volle_zwaai
)
for class in mepper bouwkundige hardrijder ratelaar; do
	picture "kolver_$class" "NODES=${ARM[$class]}" FACE=8 ZOOM=1.75 LOOK=0.7 YAW=28 PITCH=10 -- "res://modules/kolvers/figuren/$class.tscn"
done
