#!/bin/sh
# Build the libraries for every desktop system. Slarp does all of it, on any computer that it runs on.
set -eu
cd "$(dirname "$0")/../../.."
compiler=${SLARP:-slarp}
library() {
    "$compiler" com tools/muziek/slarp/bridge.slarp --library --target "$1" -o "addons/slarp-music/bin/$2"
}
library macos-universal macos/libslarp-music.dylib
library linux-x64 linux/libslarp-music.so
library windows-x64 windows/slarp-music.dll
