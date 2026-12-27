#!/bin/bash
# Build the desktop libraries from Slarp's MLIR on macOS with Xcode CLI tools.
set -euo pipefail
cd "$(dirname "$0")/../../.."
out="$PWD/build/muziek-native"
bin="$PWD/addons/slarp-music/bin"
mkdir -p "$out" "$bin"/{macos,windows,linux}
compiler=${SLARP:-slarp}
llvm=${LLVM_BIN:-/opt/homebrew/opt/llvm/bin}
export ZIG_GLOBAL_CACHE_DIR=${ZIG_GLOBAL_CACHE_DIR:-"$out/zig-cache"}
(cd "$out" && "${GODOT:-godot}" --headless --log-file "$out/header.log" --dump-gdextension-interface)
"$compiler" mlir tools/muziek/slarp/player.slarp > "$out/player.mlir"
# MLIR folds record sizes before clang sees the IR. Use the same target
# layout for those allocations and the code that indexes their fields.
compile_player() {
    local layout
    layout=$("$llvm/clang" -target "$1" -x c -S -emit-llvm /dev/null -o - | sed -n 's/^target datalayout = //p')
    test -n "$layout"
    {
        echo "module attributes {llvm.data_layout = $layout} {"
        cat "$out/player.mlir"
        echo "}"
    } | "$llvm/mlir-opt" --convert-scf-to-cf --convert-arith-to-llvm --convert-cf-to-llvm \
        --convert-func-to-llvm --reconcile-unrealized-casts |
        "$llvm/mlir-translate" --mlir-to-llvmir |
        "$llvm/clang" -target "$1" -O3 -Wno-override-module -fPIC -x ir -c - -o "$out/$2.o"
}

bridge=(-std=c++17 -O3 -fno-exceptions -fno-rtti -fvisibility=hidden -fPIC -I"$out" -c tools/muziek/native/bridge.cpp)
for arch in arm64 x86_64; do
    compile_player "$arch-apple-macos11" "$arch"
    clang++ -arch "$arch" -mmacosx-version-min=11 "${bridge[@]}" -o "$out/$arch-bridge.o"
    clang -arch "$arch" -mmacosx-version-min=11 -dynamiclib -Wl,-exported_symbol,_slarp_music_init \
        -install_name @rpath/libslarp-music.dylib "$out/$arch.o" "$out/$arch-bridge.o" -o "$out/$arch.dylib"
done
lipo -create "$out/arm64.dylib" "$out/x86_64.dylib" -output "$bin/macos/libslarp-music.dylib"
codesign -f -s - "$bin/macos/libslarp-music.dylib"

cross() {
    compile_player "$1" "$2"
    zig c++ -target "$2" "${bridge[@]}" -o "$out/$2-bridge.o"
    zig cc -target "$2" -shared -s "$out/$2.o" "$out/$2-bridge.o" -o "$out/${3##*/}"
    cp "$out/${3##*/}" "$bin/$3"
}
cross x86_64-linux-gnu x86_64-linux-gnu linux/libslarp-music.so
cross x86_64-w64-windows-gnu x86_64-windows-gnu windows/slarp-music.dll
