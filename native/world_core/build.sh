#!/usr/bin/env bash
# Builds the world core's Godot extension library: ./build.sh [debug|release]. See ../build_extension.sh.
exec bash "$(dirname "$0")/../build_extension.sh" world_core "$@"
