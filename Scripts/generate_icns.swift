#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate_icns.swift <input-image-path> <output-resources-dir> [--crop x,y,w,h]\n", stderr)
    exit(1)
}

let inputPath = CommandLine.arguments[1]
let resourcesDir = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let output1024URL = resourcesDir.appendingPathComponent("AppIcon-1024.png")
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")

var cropRect: CGRect?
if let cropFlagIdx = CommandLine.arguments.firstIndex(of: "--crop"),
   cropFlagIdx + 1 < CommandLine.arguments.count {
    let parts = CommandLine.arguments[cropFlagIdx + 1]
        .split(separator: ",")
        .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
    guard parts.count == 4, parts[2] > 0, parts[3] > 0 else {
        fputs("Error: --crop expects x,y,w,h\n", stderr)
        exit(1)
    }
    cropRect = CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
}

guard let rawImage = NSImage(contentsOfFile: inputPath) else {
    fputs("Error: could not load image at \(inputPath)\n", stderr)
    exit(1)
}

let sourceImage: NSImage
if let cropRect,
   let cgImage = rawImage.cgImage(forProposedRect: nil, context: nil, hints: nil),
   let croppedCG = cgImage.cropping(to: cropRect) {
    sourceImage = NSImage(cgImage: croppedCG, size: cropRect.size)
} else {
    sourceImage = rawImage
}

let canvasSize = NSSize(width: 1024, height: 1024)
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: 1024,
    pixelsHigh: 1024,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Error: failed to allocate bitmap rep\n", stderr)
    exit(1)
}

rep.size = canvasSize
NSGraphicsContext.saveGraphicsState()
guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("Error: failed to create NSGraphicsContext\n", stderr)
    exit(1)
}
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high

// Transparent outer canvas
NSColor.clear.setFill()
NSRect(origin: .zero, size: canvasSize).fill()

// Standard macOS HIG icon grid: 824x824 centered at (100, 100) inside 1024x1024
let iconRect = NSRect(x: 100, y: 100, width: 824, height: 824)
let cornerRadius: CGFloat = 185.0
let squirclePath = NSBezierPath(roundedRect: iconRect, xRadius: cornerRadius, yRadius: cornerRadius)

// Subtle downward macOS icon drop shadow
ctx.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.shadowBlurRadius = 20
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.set()
NSColor.black.setFill()
squirclePath.fill()
ctx.restoreGraphicsState()

// Clip artwork inside the squircle
ctx.saveGraphicsState()
squirclePath.addClip()
sourceImage.draw(
    in: iconRect,
    from: NSRect(origin: .zero, size: sourceImage.size),
    operation: .sourceOver,
    fraction: 1.0
)
ctx.restoreGraphicsState()

// Delicate top-to-bottom specular inner rim highlight
ctx.saveGraphicsState()
let insetRect = iconRect.insetBy(dx: 0.75, dy: 0.75)
let rimPath = NSBezierPath(
    roundedRect: insetRect,
    xRadius: cornerRadius - 0.75,
    yRadius: cornerRadius - 0.75
)
rimPath.lineWidth = 1.5
if let gradient = NSGradient(
    starting: NSColor.white.withAlphaComponent(0.22),
    ending: NSColor.white.withAlphaComponent(0.05)
) {
    // Stroke via clip-to-stroked-path
    let cgCtx = ctx.cgContext
    cgCtx.addPath(rimPath.cgPath)
    cgCtx.setLineWidth(1.5)
    cgCtx.replacePathWithStrokedPath()
    cgCtx.clip()
    gradient.draw(
        from: NSPoint(x: iconRect.midX, y: iconRect.maxY),
        to: NSPoint(x: iconRect.midX, y: iconRect.minY),
        options: []
    )
}
ctx.restoreGraphicsState()

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Error: failed to encode PNG\n", stderr)
    exit(1)
}
try pngData.write(to: output1024URL)

// Build .iconset using sips and compile .icns using iconutil
let fm = FileManager.default
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func runProcess(_ launchPath: String, _ arguments: [String]) throws {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: launchPath)
    proc.arguments = arguments
    try proc.run()
    proc.waitUntilExit()
    if proc.terminationStatus != 0 {
        throw NSError(domain: "generate_icns", code: Int(proc.terminationStatus))
    }
}

for (filename, size) in specs {
    let dest = iconsetDir.appendingPathComponent(filename)
    try runProcess("/usr/bin/sips", ["-z", "\(size)", "\(size)", output1024URL.path, "--out", dest.path])
}

try? fm.removeItem(at: icnsURL)
try runProcess("/usr/bin/iconutil", ["-c", "icns", iconsetDir.path, "-o", icnsURL.path])
try? fm.removeItem(at: iconsetDir)

print("Generated \(icnsURL.path)")
