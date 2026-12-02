#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APPLET_ID="plasmusic-toolbar-splayer-lyrics"

cd "$ROOT_DIR"

if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "❌ kpackagetool6 not found. Please install KDE Plasma 6 packaging tools."
    exit 1
fi

if command -v msgfmt >/dev/null 2>&1; then
    echo "🌐 Compiling translations..."
    bash "$ROOT_DIR/bin/i18n" compile
else
    echo "⚠️  msgfmt not found; skipping translation compilation."
fi

if kpackagetool6 --type Plasma/Applet --show "$APPLET_ID" >/dev/null 2>&1; then
    echo "⬆️  Upgrading $APPLET_ID..."
    kpackagetool6 --type Plasma/Applet -u "$ROOT_DIR/src"
else
    echo "📦 Installing $APPLET_ID..."
    kpackagetool6 --type Plasma/Applet -i "$ROOT_DIR/src"
fi

echo "✅ Done! If Plasma 6 caches the previous QML files, reload Plasma or log out/in:"
echo "   nohup plasmashell --replace >/dev/null 2>&1 & disown"
