#!/usr/bin/env bash
# Publishes a Crocotile model to the game: takes the newest revision of
# art/NAME-NN.crocotile, checks it and writes modellen/NAME.glb.
#
#   tools/publish_model.sh NAME [ACT ...]
#
# A model that moves gets its Theatre acts baked in, one animation per act,
# named after the act. Without ACT that is every act of the model; name acts
# to bake only those. Godot loops an animation whose act name ends in "-loop"
# and drops that ending from the name.
# BUDGET=N sets the most triangles allowed (default 5000).
# FPS=N sets the samples per second of the baked acts (default 30).
set -euo pipefail

NAME="${1:-}"
BUDGET="${BUDGET:-5000}"
FPS="${FPS:-30}"
if [[ ! "$NAME" =~ ^[a-z][a-z0-9_]*$ ]]; then
	echo "usage: tools/publish_model.sh NAME [ACT ...]   (NAME: a-z, 0-9, _)" >&2
	exit 2
fi
shift
cd "$(dirname "$0")/.."

SOURCE="$(find art -maxdepth 1 -name "$NAME-*.crocotile" | grep -E "/$NAME-[0-9]+\.crocotile$" | sort -V | tail -n 1 || true)"
if [[ -z "$SOURCE" ]]; then
	echo "no art/$NAME-NN.crocotile" >&2
	exit 1
fi

# Crocbrain never overwrites a file, so export in a folder of its own.
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$SOURCE" "$WORK/model.crocotile"

crocbrain --workspace "$WORK" --call scene_check \
	<<<"{\"source\":\"model.crocotile\",\"triangle_budget\":$BUDGET}" >"$WORK/check.json"
python3 - "$WORK/check.json" "$SOURCE" <<'PY'
import json, sys
check = json.load(open(sys.argv[1]))
print(f"{sys.argv[2]}: {check['placed_triangles']} triangles")
for name, count in check["warnings"].items():
    print(f"  warning: {name} {count}")
if "over_budget_by" in check["warnings"]:
    sys.exit("over the triangle budget; simplify it or raise BUDGET")
PY

# The acts to bake, one per line: the ones asked for, or all the model has.
crocbrain --workspace "$WORK" --call animation_inspect \
	<<<'{"source":"model.crocotile"}' >"$WORK/acts.json"
python3 - "$WORK/acts.json" "$@" <<'PY' >"$WORK/acts.txt"
import json, sys
known = [act["name"] for act in json.load(open(sys.argv[1]))["acts"]]
asked = sys.argv[2:]
for name in asked:
    if name not in known:
        sys.exit(f"no act '{name}'; the model has: {', '.join(known) or 'none'}")
print("\n".join(asked or known))
PY
mapfile -t ACTS < <(grep -v '^$' "$WORK/acts.txt" || true)

# Lit, so the model takes the light of the level like every other piece.
# One export holds one act, so every act gets a file of its own.
export_glb() {  # OUTPUT [ACT]
	python3 - "$FPS" "$@" <<'PY' >"$WORK/export.json"
import json, sys
request = {"source": "model.crocotile", "output": sys.argv[2], "unlit": False, "fps": int(sys.argv[1])}
if len(sys.argv) > 3:
    request["act"] = sys.argv[3]
print(json.dumps(request))
PY
	crocbrain --workspace "$WORK" --call asset_export <"$WORK/export.json" >/dev/null
}

if [[ ${#ACTS[@]} -eq 0 ]]; then
	export_glb model.glb
else
	PARTS=()
	for index in "${!ACTS[@]}"; do
		export_glb "act$index.glb" "${ACTS[$index]}"
		PARTS+=("$WORK/act$index.glb")
	done
	python3 tools/voeg_acts_samen.py "$WORK/model.glb" "${PARTS[@]}"
	echo "  acts: ${ACTS[*]}"
fi
mkdir -p modellen
cp "$WORK/model.glb" "modellen/$NAME.glb"
echo "-> modellen/$NAME.glb"
