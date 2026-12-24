// Makes the app icon from transparent artwork. Usage: swift scripts/make-icon.swift ARTWORK.png OUTPUT.icns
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
    NSGraphicsContext.current!.imageInterpolation = .high
    artwork.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))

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
