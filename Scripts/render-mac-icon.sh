#!/bin/bash
# macOS uygulama simgesini SVG kaynağından yeniden üretir.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v resvg >/dev/null || { echo "resvg gerekli (brew install resvg)." >&2; exit 1; }
for size in 16 32 64 128 256 512 1024; do
    resvg -w "$size" AppIcon.svg "Kokpit/Assets.xcassets/AppIcon.appiconset/icon_${size}.png"
done
