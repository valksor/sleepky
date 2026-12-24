// Puts the artwork on a rounded tile. Usage: swift scripts/make-icon.swift ARTWORK.png OUTPUT.icns
import AppKit

guard CommandLine.arguments.count == 3, let artwork = NSImage(contentsOfFile: CommandLine.arguments[1]) else {
    fatalError("usage: make-icon.swift ARTWORK.png OUTPUT.icns")
}

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // All coordinates below are on a 1024-point canvas.
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    // The background color at the edge of the artwork, so that the edge does not show.
    NSColor(deviceRed: 253 / 255, green: 254 / 255, blue: 253 / 255, alpha: 1).setFill()
    tile.fill()
    tile.addClip()
    NSGraphicsContext.current!.imageInterpolation = .high
    // The artwork reaches its own edges, so keep a margin.
    artwork.draw(in: NSRect(x: 140, y: 140, width: 744, height: 744))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let output = CommandLine.arguments[2]
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("Sleepky-\(getpid()).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let iconutil = try Process.run(
    URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", output])
iconutil.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
precondition(iconutil.terminationStatus == 0, "iconutil failed")
