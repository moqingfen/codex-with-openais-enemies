#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TEST_BINARY="${TMPDIR:-/private/tmp}/codex-enemies-tests"
MODULE_CACHE_DIR="${TMPDIR:-/private/tmp}/codex-enemies-module-cache"

mkdir -p "$MODULE_CACHE_DIR"

xcrun swiftc \
  -module-cache-path "$MODULE_CACHE_DIR" \
  "$PROJECT_DIR/Sources/InvocationCore.swift" \
  "$PROJECT_DIR/Sources/AppServerCore.swift" \
  "$PROJECT_DIR/Sources/CodexLibrary.swift" \
  "$PROJECT_DIR/Sources/TestHarness.swift" \
  -framework AppKit \
  -framework UniformTypeIdentifiers \
  -o "$TEST_BINARY"

"$TEST_BINARY"
