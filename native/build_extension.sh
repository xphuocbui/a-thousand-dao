#!/usr/bin/env bash
# Builds one native core as a Godot extension library on Windows (MinGW) or Linux, with no SCons.
# fight_core/build.sh and world_core/build.sh call it: build_extension.sh <fight_core|world_core> [debug|release]
# Writes bin/windows/<core>.windows.<target>.x86_64.dll or bin/linux/lib<core>.linux.<target>.x86_64.so.
#
# It links the prebuilt godot-cpp static library instead of going through a core's SConstruct. That file pulls in
# godot-cpp's own, which on Linux re-archives about 1,100 objects by absolute path in a single `sh -c` string, past the
# kernel's 128 KB limit for one argument ("sh: Argument list too long"), and deletes the prebuilt library first.
set -euo pipefail

if ! command -v g++ >/dev/null 2>&1; then
  if [ -n "${HOME:-}" ] && [ -d "$HOME/scoop/apps/mingw/current/bin" ]; then
    export PATH="$HOME/scoop/apps/mingw/current/bin:$PATH"
  fi
fi

NATIVE="$(cd "$(dirname "$0")" && pwd)"
CORE="${1:-}"
TARGET="${2:-debug}"

if [ -z "$CORE" ] || [ ! -d "$NATIVE/$CORE/src" ]; then
  echo "Usage: $0 <fight_core|world_core> [debug|release]" >&2
  exit 1
fi

case "$TARGET" in
  debug)
    DEFS="-O3 -DDEBUG_ENABLED"
    SUF="template_debug"
    ;;
  release)
    DEFS="-O3 -DNDEBUG"
    SUF="template_release"
    ;;
  *)
    echo "Usage: $0 <fight_core|world_core> [debug|release]" >&2
    exit 1
    ;;
esac

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    PLATFORM="windows"
    OUT="$NATIVE/../bin/windows/$CORE.windows.$SUF.x86_64.dll"
    PLATFORM_FLAGS="-DWINDOWS_ENABLED"
    LINK_FLAGS="-O3 -ffp-contract=off -flto=auto -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -shared"
    ;;
  Linux*)
    PLATFORM="linux"
    OUT="$NATIVE/../bin/linux/lib$CORE.linux.$SUF.x86_64.so"
    PLATFORM_FLAGS="-fPIC -pthread -DLINUX_ENABLED -DUNIX_ENABLED"
    LINK_FLAGS="-O3 -ffp-contract=off -flto=auto -Wl,--no-undefined -fPIC -pthread -fvisibility=hidden -s -shared"
    ;;
  *)
    echo "error: unsupported platform: $(uname -s)" >&2
    exit 1
    ;;
esac

LIB="bin/libgodot-cpp.$PLATFORM.$SUF.x86_64.a"
if [ -z "${GODOT_CPP_DIR:-}" ]; then
  GODOT_CPP_DIR="$NATIVE/godot-cpp"
  if [ ! -f "$GODOT_CPP_DIR/$LIB" ] && [ -f "$NATIVE/../prototypes/gdextension-smoke/godot-cpp/$LIB" ]; then
    GODOT_CPP_DIR="$NATIVE/../prototypes/gdextension-smoke/godot-cpp"
  fi
fi
if [ ! -f "$GODOT_CPP_DIR/$LIB" ]; then
  echo "error: $GODOT_CPP_DIR/$LIB is missing. Build it once (a few minutes):" >&2
  echo "  python -m SCons -C native/godot-cpp api_version=4.7 platform=$PLATFORM target=$SUF -j8" >&2
  echo "or point GODOT_CPP_DIR at a checkout that has it." >&2
  exit 1
fi

OBJ="$NATIVE/$CORE/obj/$PLATFORM.$SUF"
mkdir -p "$OBJ" "$(dirname "$OUT")"

FLAGS="-std=c++17 -fno-exceptions -Wwrite-strings -fvisibility=hidden -ffp-contract=off -flto=auto $PLATFORM_FLAGS $DEFS -DTHREADS_ENABLED -DGDEXTENSION"

OBJS=()
PIDS=()
for src in "$NATIVE/$CORE/src"/*.cpp; do
  obj="$OBJ/$(basename "$src" .cpp).o"
  # shellcheck disable=SC2086  # the flag strings are meant to split
  g++ -c $FLAGS "-I$GODOT_CPP_DIR/include" "-I$GODOT_CPP_DIR/gen/include" "-I$NATIVE/$CORE/src" "$src" -o "$obj" &
  PIDS+=("$!")
  OBJS+=("$obj")
done
compile_failed=0
for pid in "${PIDS[@]}"; do
  if ! wait "$pid"; then
    compile_failed=1
  fi
done
if [ "$compile_failed" -ne 0 ]; then
  exit 1
fi

TMP_OUT="$OUT.tmp.$$"
cleanup_tmp() {
  rm -f "$TMP_OUT"
}
trap cleanup_tmp EXIT
# shellcheck disable=SC2086
g++ $LINK_FLAGS -o "$TMP_OUT" "${OBJS[@]}" "$GODOT_CPP_DIR/$LIB"
mv -f "$TMP_OUT" "$OUT"
trap - EXIT
echo "built $OUT"
