#!/bin/sh
# Chạy test luật (không giao diện). Dùng: tools/runtests.sh
GODOT="${GODOT:-/c/Users/namda/tools/godot/Godot_v4.8-stable_win64_console.exe}"
cd "$(dirname "$0")/.." || exit 1
exec "$GODOT" --headless --path . -s tests/run_tests.gd
