#!/usr/bin/env bash
# WHAT: (Re)launch Angry Towers from the repository, latest code.
# HOW: Stop any previous instance started from this directory, then detach Godot.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GODOT_BIN="${GODOT:-}"
if [[ -z "$GODOT_BIN" ]]; then
	if command -v godot >/dev/null 2>&1; then
		GODOT_BIN="$(command -v godot)"
	elif [[ -x "$HOME/.local/bin/godot" ]]; then
		GODOT_BIN="$HOME/.local/bin/godot"
	else
		echo "Godot not found: install it or set GODOT=/path/to/godot" >&2
		exit 1
	fi
fi

# Stop previous instances launched from this project directory.
pkill -f "godot.*--path $DIR" 2>/dev/null || true
sleep 1

nohup "$GODOT_BIN" --path "$DIR" > /tmp/angry-towers-launch.log 2>&1 &
PID=$!
sleep 2

if kill -0 "$PID" 2>/dev/null; then
	echo "Angry Towers running (PID $PID)"
else
	echo "Failed to start; log:" >&2
	tail -n 20 /tmp/angry-towers-launch.log >&2
	exit 1
fi
