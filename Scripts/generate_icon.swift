#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}

let iconsetDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> NSBitmapImageRep {
    let size = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        fatalError("No CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = size * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cardRadius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cardRadius, cornerHeight: cardRadius, transform: nil)

    // Soft outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.015), blur: size * 0.035, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(cardPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.12, blue: 0.18, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Background gradient clipped to squircle
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.16, green: 0.20, blue: 0.30, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.09, green: 0.11, blue: 0.18, alpha: 1).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: size * 0.5, y: cardRect.maxY),
            end: CGPoint(x: size * 0.5, y: cardRect.minY),
            options: []
        )
    }

    // Subtle radial glow behind the dock
    let glowColors = [
        NSColor(calibratedRed: 0.35, green: 0.62, blue: 1.0, alpha: 0.26).cgColor,
        NSColor(calibratedRed: 0.35, green: 0.62, blue: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: size * 0.5, y: size * 0.36),
            startRadius: size * 0.02,
            endCenter: CGPoint(x: size * 0.5, y: size * 0.36),
            endRadius: size * 0.44,
            options: []
        )
    }

    // Top inner glass highlight
    ctx.addPath(cardPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.setLineWidth(max(1, size * 0.008))
    ctx.strokePath()

    // Floating glass dock bar
    let dockWidth = cardRect.width * 0.78
    let dockHeight = cardRect.height * 0.27
    let dockRect = CGRect(
        x: (size - dockWidth) / 2,
        y: cardRect.minY + cardRect.height * 0.16,
        width: dockWidth,
        height: dockHeight
    )
    let dockRadius = dockHeight * 0.38
    let dockPath = CGPath(roundedRect: dockRect, cornerWidth: dockRadius, cornerHeight: dockRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.012), blur: size * 0.03, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(dockPath)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle vertical glass sheen on dock pill
    ctx.saveGState()
    ctx.addPath(dockPath)
    ctx.clip()
    let pillColors = [
        NSColor.white.withAlphaComponent(0.28).cgColor,
        NSColor.white.withAlphaComponent(0.10).cgColor
    ] as CFArray
    if let pillGradient = CGGradient(colorsSpace: colorSpace, colors: pillColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            pillGradient,
            start: CGPoint(x: dockRect.midX, y: dockRect.maxY),
            end: CGPoint(x: dockRect.midX, y: dockRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    ctx.addPath(dockPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor)
    ctx.setLineWidth(max(1, size * 0.006))
    ctx.strokePath()

    // Four clean minimalist app tiles inside the dock
    let tileColors: [NSColor] = [
        NSColor(calibratedRed: 0.24, green: 0.65, blue: 0.99, alpha: 1),
        NSColor(calibratedRed: 0.32, green: 0.82, blue: 0.56, alpha: 1),
        NSColor(calibratedRed: 0.99, green: 0.62, blue: 0.25, alpha: 1),
        NSColor(calibratedRed: 0.69, green: 0.45, blue: 0.98, alpha: 1)
    ]
    let runningFlags = [true, false, true, false]

    let tileSize = dockHeight * 0.56
    let gap = (dockWidth - tileSize * 4) / 5.0
    let tileY = dockRect.minY + (dockHeight - tileSize) * 0.58

    for idx in 0..<4 {
        let tileX = dockRect.minX + gap + CGFloat(idx) * (tileSize + gap)
        let tileRect = CGRect(x: tileX, y: tileY, width: tileSize, height: tileSize)
        let tileRadius = tileSize * 0.26
        let tilePath = CGPath(roundedRect: tileRect, cornerWidth: tileRadius, cornerHeight: tileRadius, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.005), blur: size * 0.012, color: NSColor.black.withAlphaComponent(0.28).cgColor)
        ctx.addPath(tilePath)
        ctx.setFillColor(tileColors[idx].cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Subtle running dot under active tiles
        if runningFlags[idx] {
            let dotSize = max(2, size * 0.016)
            let dotRect = CGRect(
                x: tileRect.midX - dotSize / 2,
                y: dockRect.minY + dockHeight * 0.09,
                width: dotSize,
                height: dotSize
            )
            ctx.setFillColor(NSColor.white.withAlphaComponent(0.92).cgColor)
            ctx.fillEllipse(in: dotRect)
        }
    }

    // Minimalist floating window hint in upper area
    let hintWidth = cardRect.width * 0.52
    let hintHeight = cardRect.height * 0.26
    let hintRect = CGRect(
        x: (size - hintWidth) / 2,
        y: cardRect.maxY - cardRect.height * 0.42,
        width: hintWidth,
        height: hintHeight
    )
    let hintPath = CGPath(roundedRect: hintRect, cornerWidth: hintHeight * 0.22, cornerHeight: hintHeight * 0.22, transform: nil)
    ctx.addPath(hintPath)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.08).cgColor)
    ctx.fillPath()
    ctx.addPath(hintPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
    ctx.setLineWidth(max(1, size * 0.005))
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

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

for (filename, px) in specs {
    let rep = renderIcon(pixelSize: px)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode \(filename)\n", stderr)
        exit(1)
    }
    try png.write(to: iconsetDir.appendingPathComponent(filename))
}
