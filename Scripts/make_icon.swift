#!/usr/bin/env swift
//
// make_icon.swift — render Cue's app icon and produce Resources/AppIcon.icns.
//
// A restrained, editorial mark: a clean text-cursor (I-beam) in warm off-white
// on a warm graphite squircle. Professional and understated (Notion-like), not
// an "AI" gradient.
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

    // Warm graphite squircle with a very subtle vertical gradient.
    let inset = dim * 0.05
    let rect = CGRect(x: inset, y: inset, width: dim - 2 * inset, height: dim - 2 * inset)
    let radius = rect.width * 0.2237
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.227, green: 0.224, blue: 0.212, alpha: 1),   // #3A3A36
        NSColor(srgbRed: 0.157, green: 0.153, blue: 0.145, alpha: 1)    // #282825
    ])!
    gradient.draw(in: path, angle: -90)

    // Subtle top inner highlight for depth.
    let highlight = NSBezierPath(roundedRect: rect.insetBy(dx: dim * 0.012, dy: dim * 0.012),
                                 xRadius: radius, yRadius: radius)
    NSColor.white.withAlphaComponent(0.05).setStroke()
    highlight.lineWidth = max(1, dim * 0.004)
    highlight.stroke()

    // I-beam text cursor, warm off-white.
    let ink = NSColor(srgbRed: 0.957, green: 0.949, blue: 0.933, alpha: 1)   // #F4F2EE
    ink.setFill()
    let cx = rect.midX
    let cy = rect.midY
    let barW = dim * 0.052
    let barH = dim * 0.40
    let capW = dim * 0.176
    let capH = dim * 0.052

    func fillRounded(_ r: CGRect, _ radius: CGFloat) {
        NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    }
    // vertical stem
    fillRounded(CGRect(x: cx - barW / 2, y: cy - barH / 2, width: barW, height: barH), barW / 2)
    // top cap
    fillRounded(CGRect(x: cx - capW / 2, y: cy + barH / 2 - capH, width: capW, height: capH), capH / 2)
    // bottom cap
    fillRounded(CGRect(x: cx - capW / 2, y: cy - barH / 2, width: capW, height: capH), capH / 2)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
let resources = root.appendingPathComponent("Resources")
try? FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try? FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

let entries: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
]
for (px, name) in entries {
    try! renderPNG(size: px).write(to: iconset.appendingPathComponent(name))
}

let icns = resources.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try! proc.run()
proc.waitUntilExit()
print(proc.terminationStatus == 0 ? "✓ wrote \(icns.path)" : "✗ iconutil failed")
