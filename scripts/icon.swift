// Draws assets/Tuck.icns from assets/icon.svg: swift scripts/icon.swift
import AppKit

let drawing = NSImage(contentsOfFile: "assets/icon.svg")!, folder = NSTemporaryDirectory() + "Tuck.iconset"
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2])] {
    for scale in scales {
        let side = points * scale
        let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
        NSGraphicsContext.current!.imageInterpolation = .high
        drawing.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        try picture.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
    }
}
let pack = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", folder, "-o", "assets/Tuck.icns"])
pack.waitUntilExit()
try FileManager.default.removeItem(atPath: folder)
