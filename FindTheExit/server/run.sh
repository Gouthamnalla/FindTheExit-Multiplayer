#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
PORT="${PORT:-24680}"

exec "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
  --scene res://server/multiplayer_server.tscn \
  -- --port="$PORT"
