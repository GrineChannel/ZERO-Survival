#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
logdir="$(mktemp -d)"
trap 'rm -rf "$logdir"' EXIT
export XDG_DATA_HOME="$logdir/data"
mkdir -p "$XDG_DATA_HOME"
run_check() {
  local name="$1"
  shift
  "$GODOT" "$@" 2>&1 | tee "$logdir/$name.log"
  if grep -Eq 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$logdir/$name.log"; then
    echo "Godot reported errors during $name" >&2
    exit 1
  fi
}
run_check import --headless --path . --editor --import --quit
run_check smoke --headless --path . --script res://tests/smoke.gd
run_check persistence --headless --path . --script res://tests/persistence.gd
run_check inventory --headless --path . --script res://tests/inventory.gd
run_check clothing --headless --path . --script res://tests/clothing.gd
run_check extra_clothing --headless --path . --script res://tests/extra_clothing.gd
run_check weapon_state --headless --path . --script res://tests/weapon_state.gd
run_check weapon_integration --headless --path . --script res://tests/weapon_integration.gd
run_check storage_integration --headless --path . --script res://tests/storage_integration.gd
run_check startup --headless --path . --quit-after 120
