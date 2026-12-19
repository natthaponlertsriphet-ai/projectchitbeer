#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$PROJECT_DIR/worktime_mobile"

# Ensure Homebrew binaries (flutter, dart) are available on macOS
if [ -d "/opt/homebrew/bin" ]; then
  export PATH="/opt/homebrew/bin:$PATH"
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "Error: 'flutter' was not found on PATH." >&2
  echo "Install Flutter SDK (e.g. brew install --cask flutter) and try again." >&2
  exit 1
fi

DEVICE="${1:-chrome}"
shift || true

echo "Starting CHIT HOLDING Flutter Mobile App (device: $DEVICE)..."
cd "$APP_DIR"

if [ "$DEVICE" = "chrome" ] && [ "$#" -eq 0 ]; then
  exec flutter run -d chrome --web-port 8080
else
  exec flutter run -d "$DEVICE" "$@"
fi
