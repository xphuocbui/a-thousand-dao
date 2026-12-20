#!/usr/bin/env bash
# Ten Thousand Daos - debug terminal (Git Bash / Linux / macOS).
# Defaults to the Godot editor console whenever automation flags (--json, --stay-open, --repl, --batch-stdin,
# --cmd, --commands) are passed or export_presets.cfg is absent (avoids 60s release-export stalls in worktrees).
# For interactive human sessions with export_presets.cfg present (or explicit --release), runs the RELEASE build
# (build/bench/combat_bench.console.exe --terminal), re-exporting only when src/, assets/data/ or project.godot changed.
#   DEBUG_TERMINAL_EDITOR=1 tools/debug-terminal.sh   always use the editor console binary
#   tools/debug-terminal.sh --release ...             explicitly opt into the release bench build
#   GODOT_CONSOLE=/path/to/godot tools/debug-terminal.sh --seed 42 --color
# DeepSeek: export DEEPSEEK_API_KEY=sk-...   (or type "llm key sk-..." inside the terminal)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_CONSOLE="${GODOT_CONSOLE:-/c/Godot/Godot_v4.7.1-stable_win64_console.exe}"
if [ ! -x "$GODOT_CONSOLE" ] && ! command -v "$GODOT_CONSOLE" >/dev/null 2>&1; then
  echo "Godot console build not found at $GODOT_CONSOLE; set GODOT_CONSOLE." >&2
  exit 1
fi

EXTRA_GODOT_FLAGS=()
EXTRA_TERM_FLAGS=(--color)
USE_EDITOR=0
FORCE_RELEASE=0
PASS_ARGS=()

if [ "${DEBUG_TERMINAL_EDITOR:-0}" = "1" ]; then
  USE_EDITOR=1
fi
if [ ! -f "$ROOT/export_presets.cfg" ]; then
  USE_EDITOR=1
fi

for arg in "$@"; do
  case "$arg" in
    --release)
      FORCE_RELEASE=1
      continue
      ;;
    --json|--stay-open|--repl|--batch-stdin)
      EXTRA_GODOT_FLAGS=(--no-header)
      EXTRA_TERM_FLAGS=()
      USE_EDITOR=1
      ;;
    --no-color)
      EXTRA_TERM_FLAGS=()
      ;;
    --cmd|--cmd=*|--commands|--commands=*)
      EXTRA_TERM_FLAGS=()
      USE_EDITOR=1
      ;;
  esac
  PASS_ARGS+=("$arg")
done

if [ "$FORCE_RELEASE" = "1" ] && [ "${DEBUG_TERMINAL_EDITOR:-0}" != "1" ] && [ -f "$ROOT/export_presets.cfg" ]; then
  USE_EDITOR=0
fi

if [ "$USE_EDITOR" = "0" ]; then
  PCK="$ROOT/build/bench/combat_bench.pck"
  BENCH="$ROOT/build/bench/combat_bench.console.exe"
  if [ ! -f "$PCK" ] || [ ! -f "$BENCH" ] || [ -n "$(find "$ROOT/src" "$ROOT/assets/data" "$ROOT/project.godot" -newer "$PCK" -print -quit)" ]; then
    echo "Building the release terminal (about a minute, only after code or data changed)..." >&2
    "$GODOT_CONSOLE" --headless --path "$ROOT" --export-release "Windows Combat Bench" "$ROOT/build/bench/combat_bench.exe" >/dev/null 2>&1 || true
  fi
  if [ -f "$BENCH" ]; then
    exec "$BENCH" --headless "${EXTRA_GODOT_FLAGS[@]}" -- --terminal "${EXTRA_TERM_FLAGS[@]}" "${PASS_ARGS[@]}"
  fi
  echo "The release export failed (are the Godot 4.7.1 export templates installed?); using the editor binary." >&2
fi
exec "$GODOT_CONSOLE" --headless "${EXTRA_GODOT_FLAGS[@]}" --path "$ROOT" -s res://src/debug_terminal/terminal_main.gd -- "${EXTRA_TERM_FLAGS[@]}" "${PASS_ARGS[@]}"
