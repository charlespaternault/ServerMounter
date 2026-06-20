#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let outputDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath + "/ServeurBar/Assets.xcassets/AppIcon.appiconset"

let sizes: [(name: String, pixels: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

func drawWhiteSymbol(named name: String, in rect: CGRect, pointSize: CGFloat, context: CGContext) {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
    guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(config),
        let symbolCG = symbol.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }

    context.saveGState()
    context.translateBy(x: rect.origin.x, y: rect.origin.y)
    context.scaleBy(x: rect.width / CGFloat(symbolCG.width), y: rect.height / CGFloat(symbolCG.height))
    context.clip(to: CGRect(x: 0, y: 0, width: symbolCG.width, height: symbolCG.height), mask: symbolCG)
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: symbolCG.width, height: symbolCG.height))
    context.restoreGState()
}

func renderPNG(pixels: Int) -> Data? {
    let size = CGFloat(pixels)
    guard let context = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { return nil }

    context.setFillColor(CGColor(red: 0.12, green: 0.24, blue: 0.52, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: size, height: size))

    let symbolSide = size * 0.52
    let symbolRect = CGRect(
        x: (size - symbolSide) / 2,
        y: (size - symbolSide) / 2 - size * 0.02,
        width: symbolSide,
        height: symbolSide
    )
    drawWhiteSymbol(named: "server.rack", in: symbolRect, pointSize: size * 0.42, context: context)

    let dotSize = size * 0.16
    let dotRect = CGRect(x: size * 0.68, y: size * 0.68, width: dotSize, height: dotSize)
    context.setFillColor(NSColor.systemGreen.cgColor)
    context.fillEllipse(in: dotRect)
    context.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
    context.setLineWidth(max(1, size * 0.012))
    context.strokeEllipse(in: dotRect)

    guard let cgImage = context.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

try FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

for entry in sizes {
    guard let png = renderPNG(pixels: entry.pixels) else {
        fputs("Failed to render \(entry.name)\n", stderr)
        exit(1)
    }
    let url = URL(fileURLWithPath: outputDir).appendingPathComponent(entry.name)
    try png.write(to: url)
    print("Generated \(entry.name)")
}

print("Icons written to \(outputDir)")
