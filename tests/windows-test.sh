#!/usr/bin/env bash
# Windows test runner for Git Bash / MSYS2.
set -e

FASM=${FASM:-fasm}
RUNTIME_TEST=${1:-build/runtime-selftest.exe}
FASM_INCLUDE_DIR=${FASM_INCLUDE:-}

if [ -z "$FASM_INCLUDE_DIR" ]; then
    FASM_PATH=$(command -v "$FASM")
    FASM_DIR=$(dirname "$FASM_PATH")
    FASM_INCLUDE_DIR="$FASM_DIR/include"
fi

if [ ! -f "$FASM_INCLUDE_DIR/win64a.inc" ]; then
    echo "error: win64a.inc not found; set FASM_INCLUDE to the directory containing it" >&2
    exit 1
fi

if command -v cygpath >/dev/null 2>&1; then
    export INCLUDE="$(cygpath -w "$FASM_INCLUDE_DIR")"
else
    export INCLUDE="$FASM_INCLUDE_DIR"
fi

"$FASM" tests/runtime-windows.asm "$RUNTIME_TEST"
"$RUNTIME_TEST"
echo "Flatcore shared runtime and Windows backend tests passed."
cmd.exe //d //c call "$(cygpath -aw tests/windows-smoke.bat)"
