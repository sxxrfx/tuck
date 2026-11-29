// Renders assets/icon.svg to assets/Tuck.icns. Run from the project folder: swift scripts/icon.swift
import AppKit

let svg = NSImage(contentsOfFile: "assets/icon.svg")!
let iconset = FileManager.default.temporaryDirectory.appending(path: "Tuck.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = size * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        svg.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!
            .write(to: iconset.appending(path: name))
    }
}
let tool = Process()
tool.executableURL = URL(filePath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", iconset.path, "-o", "assets/Tuck.icns"]
try tool.run()
tool.waitUntilExit()
exit(tool.terminationStatus)
