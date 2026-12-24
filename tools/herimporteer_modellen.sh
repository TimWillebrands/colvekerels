#!/usr/bin/env bash
# Imports every model in modellen/ again. Godot imports a .glb again when the
# .glb changes, not when the script that dresses it does. So run this after a
# change to sfeer/model_import.gd or sfeer/model_materiaal.gd:
#
#   tools/herimporteer_modellen.sh
#
# Close the editor first. GODOT is the Godot binary (default: godot).
set -euo pipefail

cd "$(dirname "$0")/.."
find .godot/imported -maxdepth 1 \( -name '*.glb-*.scn' -o -name '*.glb-*.md5' \) -delete 2>/dev/null || true
"${GODOT:-godot}" --headless --path . --import 2>&1 | grep -E "ERROR|SCRIPT|WARNING: .*sfeer" || true
COUNT="$(find .godot/imported -maxdepth 1 -name '*.glb-*.scn' | wc -l)"
WANT="$(find modellen -maxdepth 1 -name '*.glb' | wc -l)"
echo "$COUNT of $WANT models imported"
[[ "$COUNT" -eq "$WANT" ]]
