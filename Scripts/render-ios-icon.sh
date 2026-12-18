#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp=$(mktemp -d)
trap 'rm "$temp/icon.png"; rmdir "$temp"' EXIT
resvg -w 1024 AppIcon-iOS.svg "$temp/icon.png"
# App Store için alfa kanalı olmayan RGB PNG.
swift - "$temp/icon.png" KokpitMobile/Assets.xcassets/AppIcon.appiconset/icon_1024.png <<'SWIFT'
import AppKit
let input = NSBitmapImageRep(data: try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))!
let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
context.draw(input.cgImage!, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
let url = URL(fileURLWithPath: CommandLine.arguments[2])
let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(destination))
SWIFT
