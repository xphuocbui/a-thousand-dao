#!/usr/bin/env bash
# Fast Godot-free C ABI build for Python tools/design/combat_sim/ (Windows MinGW & Linux).
# Zero godot-cpp, zero SCons; writes output atomically via temp file + mv -f.
set -euo pipefail

if [ -d "/c/Users/xphuo/scoop/apps/mingw/current/bin" ]; then
  export PATH="/c/Users/xphuo/scoop/apps/mingw/current/bin:$PATH"
fi

HERE="$(cd "$(dirname "$0")" && pwd)"
UNAME_S="$(uname -s)"

OBJ="$HERE/obj/py_c_api"
COMMON_FLAGS="-std=c++17 -fno-exceptions -ffp-contract=off -Wall -Wextra -fvisibility=hidden -O2 -DDEBUG_ENABLED -DFC_PROBE_ENABLED -DFC_BUILDING_DLL -I$HERE/src -I$HERE/c_api"

case "$UNAME_S" in
  MINGW*|MSYS*|CYGWIN*)
    OUT_DIR="$HERE/../../bin/windows"
    OUT="$OUT_DIR/fight_core_py.dll"
    PLATFORM_FLAGS=""
    LINK_FLAGS="-Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -shared"
    POST_LINK_FLAGS=""
    ;;
  Linux*)
    OUT_DIR="$HERE/../../bin/linux"
    OUT="$OUT_DIR/libfight_core_py.so"
    PLATFORM_FLAGS="-fPIC"
    LINK_FLAGS="-shared -s -fvisibility=hidden -Wl,--no-undefined"
    POST_LINK_FLAGS=""
    ;;
  *)
    echo "error: unsupported platform: $UNAME_S" >&2
    exit 1
    ;;
esac

mkdir -p "$OBJ" "$OUT_DIR"

TMP_OUT="$OUT.tmp.$$"
trap 'rm -f "$TMP_OUT"' EXIT

SRCS=(
  "$HERE/c_api/fight_c_api.cpp"
  "$HERE/c_api/fight_c_probe.cpp"
)

OBJS=()
PIDS=()
for src in "${SRCS[@]}"; do
  base="$(basename "$src" .cpp)"
  obj="$OBJ/$base.o"
  g++ -c $COMMON_FLAGS $PLATFORM_FLAGS "$src" -o "$obj" &
  PIDS+=("$!")
  OBJS+=("$obj")
done

for pid in "${PIDS[@]}"; do
  wait "$pid"
done

g++ $LINK_FLAGS -o "$TMP_OUT" "${OBJS[@]}" $POST_LINK_FLAGS
mv -f "$TMP_OUT" "$OUT"
trap - EXIT
echo "built $OUT"
