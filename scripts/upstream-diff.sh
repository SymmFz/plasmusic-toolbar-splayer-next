#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=== Summary against upstream baseline (main) ==="
git diff --stat main..HEAD -- src/ bin/

echo ""
echo "=== Full diff on src/ and bin/ ==="
git diff main..HEAD -- src/ bin/
