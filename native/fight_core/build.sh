#!/usr/bin/env bash
# Fast local MinGW build script for Windows (debug | release).
# Links against native/godot-cpp if its static library is built, otherwise falls back
# to prototypes/gdextension-smoke/godot-cpp. Usage: ./build.sh [debug|release]
set -euo pipefail

if [ -d "/c/Users/xphuo/scoop/apps/mingw/current/bin" ]; then
  export PATH="/c/Users/xphuo/scoop/apps/mingw/current/bin:$PATH"
fi

HERE="$(cd "$(dirname "$0")" && pwd)"
TARGET="${1:-debug}"

case "$TARGET" in
  debug)
    DEFS="-O2 -DDEBUG_ENABLED -DNDEBUG"
    SUF="template_debug"
    ;;
  release)
    DEFS="-O3 -DNDEBUG"
    SUF="template_release"
    ;;
  *)
    echo "Usage: $0 [debug|release]" >&2
    exit 1
    ;;
esac

if [ -z "${GODOT_CPP_DIR:-}" ]; then
  if [ -f "$HERE/../godot-cpp/bin/libgodot-cpp.windows.$SUF.x86_64.a" ]; then
    GODOT_CPP_DIR="$HERE/../godot-cpp"
  else
    GODOT_CPP_DIR="$HERE/../../prototypes/gdextension-smoke/godot-cpp"
  fi
fi

OUT_DIR="$HERE/../../bin/windows"
OUT="$OUT_DIR/fight_core.windows.$SUF.x86_64.dll"
OBJ="$HERE/obj/$SUF"
mkdir -p "$OBJ" "$OUT_DIR"

PTHREAD_FLAG=""
if [ "$(uname -s)" = "Linux" ]; then
  PTHREAD_FLAG="-pthread"
fi

FLAGS="-std=c++17 -fno-exceptions -Wwrite-strings -fvisibility=hidden -ffp-contract=off $PTHREAD_FLAG $DEFS -DWINDOWS_ENABLED -DTHREADS_ENABLED -DGDEXTENSION -I$GODOT_CPP_DIR/include -I$GODOT_CPP_DIR/gen/include -I$HERE/src"

shopt -s nullglob
SRCS=("$HERE/src"/*.cpp)
if [ ${#SRCS[@]} -eq 0 ]; then
  echo "error: no .cpp files found in $HERE/src" >&2
  exit 1
fi

OBJS=()
for src in "${SRCS[@]}"; do
  base="$(basename "$src" .cpp)"
  obj="$OBJ/$base.o"
  g++ -c $FLAGS "$src" -o "$obj"
  OBJS+=("$obj")
done

g++ -Wl,--no-undefined $PTHREAD_FLAG -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -shared \
  -o "$OUT" "${OBJS[@]}" "$GODOT_CPP_DIR/bin/libgodot-cpp.windows.$SUF.x86_64.a"
echo "built $OUT"
