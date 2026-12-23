#!/usr/bin/env bash
# Makes a picture from a prompt with MOSS-Image, on this machine.
#
#   tools/verzin_plaatje.sh OUT.png "PROMPT" [sd-cli options ...]
#
# Options you add win over the ones below. Useful: --seed N, -W N -H N
# (multiples of 16), --circular (tiles on both axes).
# It adds no style of its own: no palette, scaling or transparency.
# SD_CLI and SD_MODELS point to the program and the models.
set -euo pipefail

if [[ $# -lt 2 ]]; then
	echo 'usage: tools/verzin_plaatje.sh OUT.png "PROMPT" [sd-cli options ...]' >&2
	exit 2
fi
OUT="$1"
PROMPT="$2"
shift 2
if [[ -e "$OUT" ]]; then
	echo "$OUT exists; pick another name" >&2
	exit 1
fi
SD_CLI="${SD_CLI:-$HOME/stable-diffusion.cpp/build/bin/sd-cli}"
MODELS="${SD_MODELS:-$HOME/sd-models}"
mkdir -p "$(dirname "$OUT")"

# The turbo LoRA needs 8 steps and cfg 1.
LD_LIBRARY_PATH="$(dirname "$SD_CLI")${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$SD_CLI" \
	--diffusion-model "$MODELS/diffusion_models/moss_sft_q4_k.gguf" \
	--llm "$MODELS/text_encoders/qwen3.5-9b-q4_k_m.gguf" \
	--vae "$MODELS/vae/flux2-vae.safetensors" \
	--tokenizer "$MODELS/tokenizers/qwen3.5.json" \
	--lora-model-dir "$MODELS/loras" \
	--steps 8 --cfg-scale 1 --sampling-method euler \
	-W 1024 -H 1024 --offload-to-cpu \
	-p "$PROMPT<lora:moss_turbo8:1.0>" -o "$OUT" "$@"
[[ -s "$OUT" ]] || { echo "no picture made" >&2; exit 1; }
echo "-> $OUT"
