import AppKit

// Clips a square source image to a macOS-style squircle inside Apple's 1024pt
// icon grid, on a transparent canvas, and writes it as a PNG.
//
// Usage: swift Tools/Squircle.swift <source-image> <output.png>

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write("usage: Squircle.swift <source-image> <output.png>\n".data(using: .utf8)!)
    exit(1)
}

let sourcePath = args[1]
let outputPath = args[2]

let canvas: CGFloat = 1024
let inset: CGFloat = 100
let side = canvas - inset * 2

guard let source = NSImage(contentsOfFile: sourcePath) else {
    FileHandle.standardError.write("cannot read image at \(sourcePath)\n".data(using: .utf8)!)
    exit(2)
}

/// A superellipse (|x/a|^n + |y/b|^n = 1) — closer to Apple's continuous-curvature
/// icon shape than a circular corner is.
func squircle(rect: CGRect, exponent: CGFloat = 5) -> NSBezierPath {
    let path = NSBezierPath()
    let a = rect.width / 2, b = rect.height / 2
    let steps = 1440
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = rect.midX + a * copysign(pow(abs(c), 2 / exponent), c)
        let y = rect.midY + b * copysign(pow(abs(s), 2 / exponent), s)
        let point = NSPoint(x: x, y: y)
        if i == 0 { path.move(to: point) } else { path.line(to: point) }
    }
    path.close()
    return path
}

// An explicit bitmap rep keeps the output at exactly 1024px; lockFocus on a
// Retina Mac would render into a 2048px backing store instead.
let pixels = Int(canvas)
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixels,
    pixelsHigh: pixels,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    FileHandle.standardError.write("failed to allocate bitmap\n".data(using: .utf8)!)
    exit(3)
}
bitmap.size = NSSize(width: canvas, height: canvas)

guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    FileHandle.standardError.write("failed to create graphics context\n".data(using: .utf8)!)
    exit(4)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high

let content = CGRect(x: inset, y: inset, width: side, height: side)
squircle(rect: content).addClip()
source.draw(in: content, from: .zero, operation: .sourceOver, fraction: 1.0)

context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write("failed to encode PNG\n".data(using: .utf8)!)
    exit(5)
}

try png.write(to: URL(fileURLWithPath: outputPath))
