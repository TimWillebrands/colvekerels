# Sourced by tests/alles.sh, tests/net.sh and the drive.sh of the skill
# verify-torengolf, in the root of the project. Makes
# tests/thuis the home of user://, so Godot reads the settings for test runs
# (tests/thuis/godot/app_userdata/*/override.cfg) and leaves the player's own
# files alone.
export XDG_DATA_HOME="$PWD/tests/thuis"
if [ "$(uname -s)" = Darwin ]; then
	# Here Godot looks in ~/Library/Application Support/Godot instead.
	export HOME="$PWD/tests/thuis"
	mkdir -p "$HOME/Library/Application Support"
	ln -sfn ../../godot "$HOME/Library/Application Support/Godot"
	# The scripts are written for the GNU tools.
	for tools in {/opt/homebrew,/usr/local}/opt/{coreutils,findutils}/libexec/gnubin; do
		[ -d "$tools" ] && PATH="$tools:$PATH"
	done
	export PATH
fi
