#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-png-path>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let size = 1024
let rect = CGRect(x: 0, y: 0, width: size, height: size)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Failed to create bitmap representation\n", stderr)
    exit(1)
}

rep.size = NSSize(width: size, height: size)

guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("Failed to create graphics context\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = nsCtx
let cg = nsCtx.cgContext
let colorSpace = CGColorSpaceCreateDeviceRGB()

cg.setAllowsAntialiasing(true)
cg.setShouldAntialias(true)
cg.clear(rect)

// Apple HIG macOS squircle padding: 824x824 centered inside 1024x1024 canvas.
let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let tileCorner: CGFloat = 185
let tilePath = CGPath(
    roundedRect: tileRect,
    cornerWidth: tileCorner,
    cornerHeight: tileCorner,
    transform: nil
)

// Subtle ambient drop shadow under squircle.
cg.saveGState()
cg.setShadow(
    offset: CGSize(width: 0, height: -14),
    blur: 32,
    color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.42)
)
cg.addPath(tilePath)
cg.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.095, alpha: 1))
cg.fillPath()
cg.restoreGState()

// Orca dark neutral gradient inside squircle.
cg.saveGState()
cg.addPath(tilePath)
cg.clip()
if let bgGradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.141, green: 0.141, blue: 0.165, alpha: 1), // #24242A
        CGColor(red: 0.067, green: 0.067, blue: 0.078, alpha: 1), // #111114
    ] as CFArray,
    locations: [0.0, 1.0]
) {
    cg.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: 512, y: tileRect.maxY),
        end: CGPoint(x: 512, y: tileRect.minY),
        options: []
    )
}

// Subtle top highlight glow for depth.
if let glowGradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.06),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0),
    ] as CFArray,
    locations: [0.0, 1.0]
) {
    cg.drawRadialGradient(
        glowGradient,
        startCenter: CGPoint(x: 512, y: 780),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 720),
        endRadius: 460,
        options: []
    )
}
cg.restoreGState()

// Hairline inner stroke matching Orca's card border aesthetic.
cg.saveGState()
let borderRect = tileRect.insetBy(dx: 2, dy: 2)
let borderPath = CGPath(
    roundedRect: borderRect,
    cornerWidth: tileCorner - 2,
    cornerHeight: tileCorner - 2,
    transform: nil
)
cg.addPath(borderPath)
cg.setLineWidth(4)
cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
cg.strokePath()
cg.restoreGState()

// Dual concentric 270-degree open-bottom quota gauge arcs (225 deg -> -45 deg clockwise).
let center = CGPoint(x: 512, y: 494)

func makeArcCGPath(center: CGPoint, radius: CGFloat, startDeg: CGFloat, endDeg: CGFloat) -> CGPath {
    let bezier = NSBezierPath()
    bezier.appendArc(withCenter: center, radius: radius, startAngle: startDeg, endAngle: endDeg, clockwise: true)
    return bezier.cgPathCompat
}

func drawArcTrack(radius: CGFloat, width: CGFloat) {
    let path = makeArcCGPath(center: center, radius: radius, startDeg: 225, endDeg: -45)
    cg.saveGState()
    cg.addPath(path)
    cg.setLineWidth(width)
    cg.setLineCap(.round)
    cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.09))
    cg.strokePath()
    cg.restoreGState()
}

func drawActiveArc(radius: CGFloat, width: CGFloat, ratio: CGFloat, startColor: CGColor, endColor: CGColor) {
    let endDeg = 225.0 - 270.0 * ratio
    let rawPath = makeArcCGPath(center: center, radius: radius, startDeg: 225, endDeg: endDeg)
    let strokedPath = rawPath.copy(
        strokingWithWidth: width,
        lineCap: .round,
        lineJoin: .round,
        miterLimit: 10
    )

    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: 0),
        blur: 18,
        color: startColor.copy(alpha: 0.28)
    )
    cg.addPath(strokedPath)
    cg.setFillColor(startColor)
    cg.fillPath()
    cg.restoreGState()

    cg.saveGState()
    cg.addPath(strokedPath)
    cg.clip()
    if let gradient = CGGradient(
        colorsSpace: colorSpace,
        colors: [startColor, endColor] as CFArray,
        locations: [0.0, 1.0]
    ) {
        cg.drawLinearGradient(
            gradient,
            start: CGPoint(x: center.x - radius, y: center.y + radius),
            end: CGPoint(x: center.x + radius, y: center.y - radius),
            options: []
        )
    }
    cg.restoreGState()
}

// Outer track + emerald arc (Gemini pool representation)
drawArcTrack(radius: 245, width: 46)
drawActiveArc(
    radius: 245,
    width: 46,
    ratio: 0.88,
    startColor: CGColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1), // #34D399
    endColor: CGColor(red: 0.063, green: 0.725, blue: 0.506, alpha: 1)    // #10B981
)

// Inner track + Orca accent blue arc (Claude/GPT pool representation)
drawArcTrack(radius: 164, width: 42)
drawActiveArc(
    radius: 164,
    width: 42,
    ratio: 0.78,
    startColor: CGColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1), // #60A5FA
    endColor: CGColor(red: 0.231, green: 0.510, blue: 0.965, alpha: 1)    // #3B82F6
)

// Minimal center status dot.
let dotRadius: CGFloat = 28
let dotRect = CGRect(
    x: center.x - dotRadius,
    y: center.y - dotRadius,
    width: dotRadius * 2,
    height: dotRadius * 2
)
cg.saveGState()
cg.setFillColor(CGColor(red: 0.957, green: 0.957, blue: 0.961, alpha: 0.94)) // #F4F4F5
cg.fillEllipse(in: dotRect)
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}

do {
    try FileManager.default.createDirectory(
        at: outputURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try pngData.write(to: outputURL, options: .atomic)
} catch {
    fputs("Failed to write PNG: \(error)\n", stderr)
    exit(1)
}

extension NSBezierPath {
    var cgPathCompat: CGPath {
        if #available(macOS 14.0, *) {
            return self.cgPath
        }
        let path = CGMutablePath()
        var points = [CGPoint](repeating: .zero, count: 3)
        for index in 0..<elementCount {
            switch element(at: index, associatedPoints: &points) {
            case .moveTo: path.move(to: points[0])
            case .lineTo: path.addLine(to: points[0])
            case .curveTo, .cubicCurveTo: path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .quadraticCurveTo: path.addQuadCurve(to: points[1], control: points[0])
            case .closePath: path.closeSubpath()
            @unknown default: break
            }
        }
        return path
    }
}
