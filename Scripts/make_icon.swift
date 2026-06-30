#!/usr/bin/env swift
//
// make_icon.swift — render Cue's app icon and produce Resources/AppIcon.icns.
//
// The glyph depicts inline autocomplete: solid "typed" text, a bright caret,
// then a faded "ghost" suggestion — on a modern indigo→violet squircle.
//
// Usage: swift Scripts/make_icon.swift
//
import AppKit
import Foundation

func renderPNG(size: Int) -> Data {
    let dim = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx

    // Squircle background with a vertical gradient.
    let inset = dim * 0.06
    let rect = CGRect(x: inset, y: inset, width: dim - 2 * inset, height: dim - 2 * inset)
    let radius = rect.width * 0.2237
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.38, green: 0.44, blue: 1.00, alpha: 1),
        NSColor(srgbRed: 0.56, green: 0.34, blue: 0.96, alpha: 1)
    ])!
    gradient.draw(in: path, angle: -90)

    // Inline-autocomplete glyph, centered on one text line.
    let h = rect.height * 0.15
    let yMid = rect.midY
    let gap = rect.width * 0.035
    var x = rect.minX + rect.width * 0.20

    func bar(width: CGFloat, height: CGFloat, alpha: CGFloat) {
        let barRect = CGRect(x: x, y: yMid - height / 2, width: width, height: height)
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: barRect, xRadius: height / 2, yRadius: height / 2).fill()
        x += width + gap
    }

    bar(width: rect.width * 0.26, height: h, alpha: 1.0)        // typed text
    bar(width: rect.width * 0.045, height: h * 1.45, alpha: 1.0) // caret
    bar(width: rect.width * 0.30, height: h, alpha: 0.45)      // ghost suggestion

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
let resources = root.appendingPathComponent("Resources")
try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try? FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

// (pixelSize, fileName) pairs per Apple's iconset convention.
let entries: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
]
for (px, name) in entries {
    let data = renderPNG(size: px)
    try! data.write(to: iconset.appendingPathComponent(name))
}

// Convert to .icns.
let icns = resources.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try! proc.run()
proc.waitUntilExit()
print(proc.terminationStatus == 0 ? "✓ wrote \(icns.path)" : "✗ iconutil failed")
