// Run using Swift on macOS from the repository root to regenerate the app icon.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func iconPNG(size: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                           bytesPerRow: size * 4, space: space,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 512
    canvas.scaleBy(x: scale, y: scale)
    let tile = CGRect(x: 48, y: 48, width: 416, height: 416)
    let shape = CGPath(roundedRect: tile, cornerWidth: 97, cornerHeight: 97, transform: nil)
    canvas.saveGState()
    canvas.addPath(shape)
    canvas.clip()
    let colors = [
        CGColor(red: 0.10, green: 0.20, blue: 0.23, alpha: 1),
        CGColor(red: 0.035, green: 0.076, blue: 0.095, alpha: 1)
    ]
    let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1])!
    canvas.drawLinearGradient(gradient, start: CGPoint(x: 128, y: 464), end: CGPoint(x: 365, y: 48),
                              options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    canvas.restoreGState()
    canvas.addPath(shape)
    canvas.setStrokeColor(red: 0.37, green: 0.67, blue: 0.69, alpha: 0.35)
    canvas.setLineWidth(2)
    canvas.strokePath()
    let outer = CGRect(x: 111, y: 111, width: 290, height: 290)
    canvas.setStrokeColor(red: 0.39, green: 0.76, blue: 0.72, alpha: 0.19)
    canvas.setLineWidth(10)
    canvas.strokeEllipse(in: outer)
    canvas.addLines(between: [
        .init(x: 139, y: 252), .init(x: 202, y: 252), .init(x: 226, y: 298),
        .init(x: 258, y: 208), .init(x: 291, y: 280), .init(x: 309, y: 252),
        .init(x: 373, y: 252)
    ])
    canvas.setStrokeColor(red: 0.48, green: 0.97, blue: 0.79, alpha: 1)
    canvas.setLineWidth(15)
    canvas.setLineCap(.round)
    canvas.setLineJoin(.round)
    canvas.strokePath()
    let bytes = NSMutableData()
    let image = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(image, canvas.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(image))
    return bytes as Data
}

func header(_ type: String, length: Int) -> Data {
    var encodedLength = UInt32(length).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &encodedLength) { Data($0) }
}

var payload = Data()
for (type, size) in [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                     ("ic08", 256), ("ic09", 512), ("ic10", 1024)] {
    let png = iconPNG(size: size)
    payload.append(header(type, length: png.count + 8))
    payload.append(png)
}
try (header("icns", length: payload.count + 8) + payload)
    .write(to: URL(fileURLWithPath: "Resources/AppIcon.icns"), options: .atomic)
