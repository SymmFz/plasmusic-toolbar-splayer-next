#!/usr/bin/env bash
set -euo pipefail

APPLET_ID="plasmusic-toolbar-splayer-lyrics"

if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "❌ kpackagetool6 not found."
    exit 1
fi

echo "🗑️  Removing $APPLET_ID..."
kpackagetool6 --type Plasma/Applet -r "$APPLET_ID"
echo "✅ Uninstalled $APPLET_ID."
