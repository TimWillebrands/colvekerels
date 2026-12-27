# Godot Wasm

The game uses the Wasmtime build of [Godot Wasm v0.5.0-godot-4](https://github.com/ashtonmeuser/godot-wasm/releases/tag/v0.5.0-godot-4).
The archive `asset-library-wasmtime.zip` has SHA-256
`9e4d31c202f28712ed5e4b91535f0fadbd093e4988ad784c9a87ea42b8780934`.

The libraries under `bin/` are unchanged. The extension descriptor names
the actual desktop architectures (Linux and Windows x86-64, macOS universal).
The Windows import library and export table are only needed for linking.

The notices cover the extension, godot-cpp and Wasmtime. See the upstream
[godot-cpp pin](https://github.com/godotengine/godot-cpp/tree/e83fd0904c13356ed1d4c3d09f8bb9132bdc6b77)
and [runtime defaults](https://github.com/ashtonmeuser/godot-wasm/blob/v0.5.0-godot-4/utils.py).
The only module loaded by the game is `res://modules/muziek/music.wasm`.
It has no imports. The game supplies no host extensions.
