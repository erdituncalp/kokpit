#!/bin/bash
# TailscaleKit.xcframework'ü (KokpitMobile'ın gömülü Tailscale'i) kaynaktan derler ve Vendor/ altına koyar.
# Gerekenler: Xcode ve PATH'te Go (go.dev). Çatı depoya girmez; depoyu yeni çeken bunu bir kez çalıştırır.
set -euo pipefail

# Sürüm sabit: yükseltmek için bu satırı değiştir, betiği yeniden çalıştır ve uygulamayı telefonda dene.
COMMIT=6e39932dde8ba75d13a79281cb0792d78e74e79f

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v go >/dev/null || { echo "Go bulunamadı. https://go.dev/dl adresinden kur ve yeniden dene." >&2; exit 1; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kokpit-tailscalekit.XXXXXXXX")"
trap 'rm -rf -- "$WORK"' EXIT
git clone --quiet https://github.com/tailscale/libtailscale.git "$WORK"
git -C "$WORK" checkout --quiet "$COMMIT"
# Anthropic anahtarı derleme araçlarının ortamına taşınmaz.
(cd "$WORK/swift" && env -u ANTHROPIC_API_KEY make ios-fat)

rm -rf "$ROOT/Vendor/TailscaleKit.xcframework"
mkdir -p "$ROOT/Vendor"
cp -R "$WORK/swift/build/Build/Products/Release-iphonefat/TailscaleKit.xcframework" "$ROOT/Vendor/"
cp "$WORK/LICENSE" "$ROOT/Vendor/TailscaleKit-LICENSE"
echo "Hazır: Vendor/TailscaleKit.xcframework"
