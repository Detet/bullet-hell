#!/usr/bin/env bash
# Build the web version and stage it for publishing as a claude.ai artifact.
# Usage: tools/build_web.sh GODOT_BINARY OUT_DIR
# Needs the 4.5.1 web_nothreads_release template in ~/.local/share/godot/export_templates/4.5.1.stable/
# The artifact host only serves known file types (max 15 MB each), so the
# engine is gzipped and both binaries get .wasm names; index.html unpacks them.
set -euo pipefail
G="$1"; OUT="$2"
cd "$(dirname "$0")/.."
mkdir -p build/web "$OUT"
"$G" --headless --path . --export-release "Web" build/web/index.html >/dev/null 2>&1
gzip -9 -c build/web/index.wasm > "$OUT/engine.gz.wasm"
cp build/web/index.pck "$OUT/game-pck.wasm"
cp build/web/index.js build/web/index.audio.worklet.js build/web/index.audio.position.worklet.js build/web/index.png "$OUT/"
python3 tools/web_page.py build/web/index.html "$OUT/index.html"
echo "staged in $OUT"
