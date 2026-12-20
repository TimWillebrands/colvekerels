#!/usr/bin/env bash
# Publishes a Crocotile model to the game: takes the newest revision of
# art/NAME-NN.crocotile, checks it and writes modellen/NAME.glb.
#
#   tools/publish_model.sh NAME [ACT]
#
# ACT is the Theatre act to bake into the model, if it moves.
# BUDGET=N sets the most triangles allowed (default 5000).
set -euo pipefail

NAME="${1:-}"
ACT="${2:-}"
BUDGET="${BUDGET:-5000}"
if [[ ! "$NAME" =~ ^[a-z][a-z0-9_]*$ ]]; then
	echo "usage: tools/publish_model.sh NAME [ACT]   (NAME: a-z, 0-9, _)" >&2
	exit 2
fi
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

# Lit, so the model takes the light of the level like every other piece.
python3 - "$ACT" <<'PY' >"$WORK/export.json"
import json, sys
request = {"source": "model.crocotile", "output": "model.glb", "unlit": False}
if sys.argv[1]:
    request["act"] = sys.argv[1]
print(json.dumps(request))
PY
crocbrain --workspace "$WORK" --call asset_export <"$WORK/export.json" >/dev/null
mkdir -p modellen
cp "$WORK/model.glb" "modellen/$NAME.glb"
echo "-> modellen/$NAME.glb"
