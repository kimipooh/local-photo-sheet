#!/bin/bash
# アイコン原稿 Resources/AppIcon.svg から Resources/AppIcon.icns を作る。原稿を変えたときだけ実行する。
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d "${TMPDIR:-/tmp}/lps-icon.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/AppIcon.iconset"

cat > "$WORK/render.swift" <<'SWIFT'
import AppKit

let svg = NSImage(contentsOfFile: CommandLine.arguments[1])!
let folder = URL(fileURLWithPath: CommandLine.arguments[2])
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = points * scale
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        svg.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png.write(to: folder.appendingPathComponent(name))
    }
}
SWIFT

swiftc -module-cache-path "$WORK/modules" -o "$WORK/render" "$WORK/render.swift"
"$WORK/render" Resources/AppIcon.svg "$WORK/AppIcon.iconset"
iconutil -c icns -o Resources/AppIcon.icns "$WORK/AppIcon.iconset"
echo "作成: Resources/AppIcon.icns"
