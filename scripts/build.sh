#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Codex with OpenAI's Enemies"
APP_DIR="$PROJECT_DIR/dist/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MODULE_CACHE_DIR="${TMPDIR:-/private/tmp}/codex-enemies-module-cache"

mkdir -p "$CONTENTS_DIR/MacOS" "$CONTENTS_DIR/Resources" "$MODULE_CACHE_DIR"

xcrun swiftc \
  -O \
  -target arm64-apple-macos13.0 \
  -module-cache-path "$MODULE_CACHE_DIR" \
  "$PROJECT_DIR/Sources/InvocationCore.swift" \
  "$PROJECT_DIR/Sources/SecureAPIKeyStore.swift" \
  "$PROJECT_DIR/Sources/AppServerCore.swift" \
  "$PROJECT_DIR/Sources/CodexLibrary.swift" \
  "$PROJECT_DIR/Sources/AIBotCodexAssistantApp.swift" \
  "$PROJECT_DIR/Sources/SettingsV12.swift" \
  -framework SwiftUI \
  -framework AppKit \
  -framework Security \
  -framework UniformTypeIdentifiers \
  -o "$CONTENTS_DIR/MacOS/CodexSupplementModels"

cp "$PROJECT_DIR/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$PROJECT_DIR/Assets/AppIcon.icns" "$CONTENTS_DIR/Resources/AppIcon.icns"
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

echo "Built: $APP_DIR"

