#!/usr/bin/xcrun swift  // Wordwalk mascot pipeline (SPEC §13).  //  // Usage: ./scripts/mascot/mascot.swift [--preview <file.png>]  //
// Reads the owner's images from pics/ (never modifies them), then for each mood:
//  1. removes the background and the floor shadow with Vision foreground-instance masking;
//  2. trims to the subject;
//  3. places every mood on one shared canvas with the same scale and ground baseline,
//     so Biscuit does not jump between moods;
//  4. exports into Wordwalk/Resources/Assets.xcassets/Mascot.
// It also renders the app icon from the neutral mood. Safe to re-run at any time.

import AppKit
import CoreImage
import Foundation
import UniformTypeIdentifiers
import Vision

let moods = ["neutral", "greeting", "joy", "pride", "surprise", "thinking", "oops", "sad", "sleeping"]

/// Per-mood scale corrections, for a source image whose dog is drawn larger or smaller
/// than the others. 1.0 keeps the source scale. In `joy` the dog is mid-jump and drawn smaller.
let scaleCorrections: [String: Double] = ["joy": 1.15]

/// Per-mood lift above the ground, as a fraction of the canvas height (keeps the jump in `joy`).
let lifts: [String: Double] = ["joy": 0.05]

/// Pixels whose mask alpha is below this are treated as background (cuts the soft floor shadow).
let alphaCutoff: UInt8 = 40

let scriptURL = URL(fileURLWithPath: #filePath)
let repoRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let sourceDirectory = repoRoot.appendingPathComponent("pics")
let assetsDirectory = repoRoot.appendingPathComponent("Wordwalk/Resources/Assets.xcassets")
let mascotDirectory = assetsDirectory.appendingPathComponent("Mascot")
let iconDirectory = assetsDirectory.appendingPathComponent("AppIcon.appiconset")

struct PipelineError: Error, CustomStringConvertible {
    let description: String
}

let sRGB: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

// MARK: - Pixel buffer helpers

/// A premultiplied RGBA8 bitmap with the origin at the top-left.
struct Bitmap {
    var width: Int
    var height: Int
    var pixels: [UInt8]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
    }

    init(_ image: CGImage) throws {
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        self.init(width: image.width, height: image.height)
        try withContext { context in context.draw(image, in: rect) }
    }

    mutating func withContext(_ body: (CGContext) throws -> Void) throws {
        let (width, height) = (self.width, self.height)
        try pixels.withUnsafeMutableBytes { raw in
            guard
                let context = CGContext(
                    data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: sRGB,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw PipelineError(description: "Cannot create a bitmap context") }
            context.interpolationQuality = .high
            try body(context)
        }
    }

    func makeImage() throws -> CGImage {
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
            let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: sRGB,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw PipelineError(description: "Cannot create an image") }
        return image
    }

    /// Bounding box of pixels with alpha above the cutoff, in top-left coordinates.
    func opaqueBounds(cutoff: UInt8) -> CGRect? {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > cutoff {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Zeroes pixels whose alpha is below the cutoff, keeping the soft edge above it.
    mutating func clearBelow(cutoff: UInt8) {
        for index in stride(from: 0, to: pixels.count, by: 4) where pixels[index + 3] <= cutoff {
            pixels[index] = 0
            pixels[index + 1] = 0
            pixels[index + 2] = 0
            pixels[index + 3] = 0
        }
    }
}

// MARK: - Steps

func cutout(_ url: URL) throws -> Bitmap {
    let handler = VNImageRequestHandler(url: url)
    let request = VNGenerateForegroundInstanceMaskRequest()
    try handler.perform([request])
    guard let observation = request.results?.first else {
        throw PipelineError(description: "No subject found in \(url.lastPathComponent)")
    }
    let buffer = try observation.generateMaskedImage(
        ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
    let image = CIImage(cvPixelBuffer: buffer)
    guard let cgImage = CIContext().createCGImage(image, from: image.extent) else {
        throw PipelineError(description: "Cannot render the cutout of \(url.lastPathComponent)")
    }
    var bitmap = try Bitmap(cgImage)
    bitmap.clearBelow(cutoff: alphaCutoff)
    return bitmap
}

func writePNG(_ image: CGImage, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw PipelineError(description: "Cannot write \(url.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw PipelineError(description: "Cannot write \(url.path)") }
}

func writeJSON(_ object: Any, to url: URL) throws {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: url)
}

func loadImage(_ url: URL) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { throw PipelineError(description: "Cannot read \(url.path)") }
    return image
}

func resized(_ image: CGImage, to size: Int) throws -> CGImage {
    var bitmap = Bitmap(width: size, height: size)
    try bitmap.withContext { $0.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size)) }
    return try bitmap.makeImage()
}

// MARK: - Main

var previewPath: String?
if let index = CommandLine.arguments.firstIndex(of: "--preview"), index + 1 < CommandLine.arguments.count {
    previewPath = CommandLine.arguments[index + 1]
}

struct Subject {
    var mood: String
    var image: CGImage
    var bounds: CGRect
    var scale: Double
    var lift: Double
}

var subjects: [Subject] = []
for mood in moods {
    let url = sourceDirectory.appendingPathComponent("\(mood).png")
    let bitmap = try cutout(url)
    guard let bounds = bitmap.opaqueBounds(cutoff: alphaCutoff) else {
        throw PipelineError(description: "Empty cutout for \(mood)")
    }
    let subject = Subject(
        mood: mood, image: try bitmap.makeImage(), bounds: bounds, scale: scaleCorrections[mood] ?? 1.0,
        lift: lifts[mood] ?? 0)
    subjects.append(subject)
    print(
        "\(mood): subject \(Int(bounds.width))×\(Int(bounds.height)) at x \(Int(bounds.minX)), bottom \(Int(bounds.maxY))"
    )
}

// One canvas for every mood: same scale, feet on the same baseline, centered horizontally.
let padding = 8.0
let canvasWidth = Int((subjects.map { $0.bounds.width * $0.scale }.max() ?? 0) + 2 * padding)
let tallest = subjects.map { $0.bounds.height * $0.scale }.max() ?? 0
let canvasHeight = Int(
    (subjects.map { $0.bounds.height * $0.scale + $0.lift * tallest }.max() ?? 0) + padding)
print("canvas: \(canvasWidth)×\(canvasHeight)")

for subject in subjects {
    var canvas = Bitmap(width: canvasWidth, height: canvasHeight)
    let scale = subject.scale
    let drawnWidth = subject.bounds.width * scale
    let drawnHeight = subject.bounds.height * scale
    // CoreGraphics uses a bottom-left origin: the subject's bottom sits on y = 0 (plus any lift).
    let target = CGRect(
        x: (Double(canvasWidth) - drawnWidth) / 2, y: subject.lift * tallest, width: drawnWidth,
        height: drawnHeight)
    let sourceRect = subject.bounds
    guard let cropped = subject.image.cropping(to: sourceRect) else {
        throw PipelineError(description: "Cannot crop \(subject.mood)")
    }
    try canvas.withContext { $0.draw(cropped, in: target) }
    let name = "biscuit-\(subject.mood)"
    let imageset = mascotDirectory.appendingPathComponent("\(name).imageset")
    try? FileManager.default.removeItem(at: imageset)
    try writePNG(try canvas.makeImage(), to: imageset.appendingPathComponent("\(name).png"))
    try writeJSON(
        [
            "images": [["filename": "\(name).png", "idiom": "universal", "scale": "2x"]],
            "info": ["author": "xcode", "version": 1],
        ], to: imageset.appendingPathComponent("Contents.json"))
}
try writeJSON(["info": ["author": "xcode", "version": 1]], to: mascotDirectory.appendingPathComponent("Contents.json"))

// MARK: App icon: Biscuit's head and shoulders on a deep evening-blue square.

guard let neutral = subjects.first(where: { $0.mood == "neutral" }) else {
    throw PipelineError(description: "The neutral mood is required for the app icon")
}
let iconSize = 1024
var icon = Bitmap(width: iconSize, height: iconSize)
try icon.withContext { context in
    let colors = [
        CGColor(srgbRed: 0.20, green: 0.23, blue: 0.36, alpha: 1),
        CGColor(srgbRed: 0.09, green: 0.10, blue: 0.17, alpha: 1),
    ]
    guard let gradient = CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: [0, 1])
    else { throw PipelineError(description: "Cannot create the icon gradient") }
    context.drawLinearGradient(
        gradient, start: CGPoint(x: 0, y: Double(iconSize)), end: CGPoint(x: 0, y: 0), options: [])
    // Show the top 64% of the dog (ears, face, chest), wide enough to fill most of the icon.
    let visibleFraction = 0.64
    let crop = CGRect(
        x: neutral.bounds.minX, y: neutral.bounds.minY,
        width: neutral.bounds.width, height: neutral.bounds.height * visibleFraction)
    guard let head = neutral.image.cropping(to: crop) else { throw PipelineError(description: "Cannot crop the icon") }
    let width = Double(iconSize) * 0.78
    let height = width * crop.height / crop.width
    context.draw(head, in: CGRect(x: (Double(iconSize) - width) / 2, y: 0, width: width, height: height))
}
let iconImage = try icon.makeImage()
try? FileManager.default.removeItem(at: iconDirectory)
var iconEntries: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let filename = "icon-\(pixels).png"
        if !FileManager.default.fileExists(atPath: iconDirectory.appendingPathComponent(filename).path) {
            try writePNG(try resized(iconImage, to: pixels), to: iconDirectory.appendingPathComponent(filename))
        }
        iconEntries.append([
            "filename": filename, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)",
        ])
    }
}
try writeJSON(
    ["images": iconEntries, "info": ["author": "xcode", "version": 1]],
    to: iconDirectory.appendingPathComponent("Contents.json"))

// MARK: Optional preview sheet on a dark background, with the shared baseline marked.

if let previewPath {
    let cell = 300
    var sheet = Bitmap(width: cell * 4, height: cell * 3)
    try sheet.withContext { context in
        context.setFillColor(CGColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: cell * 4, height: cell * 3))
        let fit = Double(cell - 40) / Double(max(canvasWidth, canvasHeight))
        for (index, subject) in subjects.enumerated() {
            let column = index % 3
            let row = 2 - index / 3
            let origin = CGPoint(x: column * cell + 20, y: row * cell + 30)
            let image = try loadImage(
                mascotDirectory.appendingPathComponent("biscuit-\(subject.mood).imageset/biscuit-\(subject.mood).png"))
            context.draw(
                image,
                in: CGRect(
                    x: origin.x, y: origin.y, width: Double(canvasWidth) * fit, height: Double(canvasHeight) * fit))
            context.setStrokeColor(CGColor(srgbRed: 0.9, green: 0.3, blue: 0.3, alpha: 0.8))
            context.stroke(CGRect(x: origin.x, y: origin.y, width: Double(canvasWidth) * fit, height: 0.5))
        }
        context.draw(iconImage, in: CGRect(x: cell * 3 + 25, y: cell + 25, width: cell - 50, height: cell - 50))
    }
    try writePNG(try sheet.makeImage(), to: URL(fileURLWithPath: previewPath))
    print("preview: \(previewPath)")
}

print("Mascot images and app icon updated.")
