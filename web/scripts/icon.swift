// The icon for the iPhone Home Screen: the design of the Mac icon (scripts/mascot/mascot.swift) on a full square,
// because iOS rounds the corners itself and shows transparent ones as black.
// Usage: swift web/scripts/icon.swift <biscuit-neutral.png> <icon.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let paths = CommandLine.arguments
guard paths.count == 3, let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: paths[1]) as CFURL, nil),
    let dog = CGImageSourceCreateImageAtIndex(source, 0, nil), let space = CGColorSpace(name: CGColorSpace.sRGB)
else { fatalError("usage: icon.swift <biscuit-neutral.png> <icon.png>") }

// The visible part of the picture: its margins are empty.
let width = dog.width, height = dog.height
var pixels = [UInt8](repeating: 0, count: width * height * 4)
let info = CGImageAlphaInfo.premultipliedLast.rawValue
CGContext(
    data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: info)?
    .draw(dog, in: CGRect(x: 0, y: 0, width: width, height: height))
var left = width, right = 0, top = height, bottom = 0
for y in 0..<height {
    for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 40 {
        (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
    }
}
let size = 1024.0
guard
    let head = dog.cropping(
        to: CGRect(x: left, y: top, width: right - left + 1, height: Int(Double(bottom - top + 1) * 0.64))),
    let context = CGContext(
        data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(srgbRed: 0.20, green: 0.23, blue: 0.36, alpha: 1), CGColor(srgbRed: 0.09, green: 0.10, blue: 0.17, alpha: 1),
        ] as CFArray, locations: [0, 1])
else { fatalError("cannot draw") }
context.interpolationQuality = .high
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: .zero, options: [])
let w = size * 0.74
context.draw(head, in: CGRect(x: (size - w) / 2, y: 0, width: w, height: w * Double(head.height) / Double(head.width)))
guard let image = context.makeImage(),
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: paths[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("cannot save") }
CGImageDestinationAddImage(out, image, nil)
guard CGImageDestinationFinalize(out) else { fatalError("cannot save") }
