#!/usr/bin/env bash
# Builds the fight core's Godot extension library: ./build.sh [debug|release]. See ../build_extension.sh.
exec bash "$(dirname "$0")/../build_extension.sh" fight_core "$@"
