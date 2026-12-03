#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ rgb: UInt32) -> CGColor {
    CGColor(
        red: CGFloat((rgb >> 16) & 255) / 255,
        green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255,
        alpha: 1
    )
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height),
           cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawIcon(size: Int, to url: URL) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(size))
    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: -scale)

    func shade(_ path: CGPath, _ colors: [UInt32], from: CGPoint, to: CGPoint) {
        let gradient = CGGradient(colorsSpace: space, colors: colors.map(color) as CFArray, locations: nil)!
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(gradient, start: from, end: to,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    func stroke(_ path: CGPath, _ rgb: UInt32, width: CGFloat, opacity: CGFloat = 1) {
        context.setStrokeColor(color(rgb).copy(alpha: opacity)!)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.addPath(path)
        context.strokePath()
    }

    let plate = CGMutablePath()
    plate.move(to: CGPoint(x: 370, y: 102))
    plate.addLine(to: CGPoint(x: 654, y: 102))
    plate.addCurve(to: CGPoint(x: 922, y: 370), control1: CGPoint(x: 851, y: 102), control2: CGPoint(x: 922, y: 173))
    plate.addLine(to: CGPoint(x: 922, y: 654))
    plate.addCurve(to: CGPoint(x: 654, y: 922), control1: CGPoint(x: 922, y: 851), control2: CGPoint(x: 851, y: 922))
    plate.addLine(to: CGPoint(x: 370, y: 922))
    plate.addCurve(to: CGPoint(x: 102, y: 654), control1: CGPoint(x: 173, y: 922), control2: CGPoint(x: 102, y: 851))
    plate.addLine(to: CGPoint(x: 102, y: 370))
    plate.addCurve(to: CGPoint(x: 370, y: 102), control1: CGPoint(x: 102, y: 173), control2: CGPoint(x: 173, y: 102))
    plate.closeSubpath()
    shade(plate, [0x455057, 0x252C31, 0x15191D], from: CGPoint(x: 256, y: 110), to: CGPoint(x: 736, y: 890))
    if size >= 32 {
        stroke(plate, 0x91A1A9, width: 5, opacity: 0.42)
    }

    let mouse = CGMutablePath()
    mouse.move(to: CGPoint(x: 508, y: 225))
    mouse.addCurve(to: CGPoint(x: 718, y: 423), control1: CGPoint(x: 633, y: 217), control2: CGPoint(x: 713, y: 287))
    mouse.addCurve(to: CGPoint(x: 742, y: 585), control1: CGPoint(x: 721, y: 493), control2: CGPoint(x: 743, y: 535))
    mouse.addCurve(to: CGPoint(x: 542, y: 799), control1: CGPoint(x: 744, y: 728), control2: CGPoint(x: 671, y: 797))
    mouse.addCurve(to: CGPoint(x: 296, y: 682), control1: CGPoint(x: 436, y: 801), control2: CGPoint(x: 324, y: 752))
    mouse.addCurve(to: CGPoint(x: 322, y: 550), control1: CGPoint(x: 274, y: 628), control2: CGPoint(x: 300, y: 588))
    mouse.addCurve(to: CGPoint(x: 344, y: 435), control1: CGPoint(x: 343, y: 514), control2: CGPoint(x: 343, y: 479))
    mouse.addCurve(to: CGPoint(x: 508, y: 225), control1: CGPoint(x: 344, y: 308), control2: CGPoint(x: 395, y: 233))
    mouse.closeSubpath()

    context.saveGState()
    context.translateBy(x: 0, y: 15)
    context.setFillColor(color(0x0B0F12))
    context.addPath(mouse)
    context.fillPath()
    context.restoreGState()

    shade(mouse, [0xE1E7E9, 0xA6B3B9, 0x6B7E88], from: CGPoint(x: 388, y: 236), to: CGPoint(x: 684, y: 778))
    if size >= 32 {
        stroke(mouse, 0xEAF0F1, width: 5, opacity: 0.62)
    }

    let seam = CGMutablePath()
    seam.move(to: CGPoint(x: 516, y: 231))
    seam.addCurve(to: CGPoint(x: 515, y: 471), control1: CGPoint(x: 504, y: 304), control2: CGPoint(x: 507, y: 418))
    seam.move(to: CGPoint(x: 349, y: 459))
    seam.addCurve(to: CGPoint(x: 717, y: 451), control1: CGPoint(x: 447, y: 490), control2: CGPoint(x: 583, y: 488))
    stroke(seam, 0x38464D, width: size <= 32 ? 19 : 11)

    let wheel = rounded(472, 285, 81, 155, 39)
    shade(wheel, [0x283C42, 0x17282D], from: CGPoint(x: 475, y: 290), to: CGPoint(x: 550, y: 435))
    let tread = rounded(487, 303, 51, 119, 24)
    shade(tread, [0xB5EAD9, 0x5FB7A3], from: CGPoint(x: 488, y: 308), to: CGPoint(x: 537, y: 419))

    let sideWheel = rounded(291, 555, 87, 54, 26)
    shade(sideWheel, [0x26373D, 0x162229], from: CGPoint(x: 294, y: 555), to: CGPoint(x: 376, y: 609))
    let sideTread = rounded(298, 563, 67, 36, 17)
    shade(sideTread, [0xB5EAD9, 0x509A8A], from: CGPoint(x: 302, y: 565), to: CGPoint(x: 362, y: 598))
    if size >= 64 {
        let grooves = CGMutablePath()
        for y in [328.0, 349.0, 370.0, 391.0] {
            grooves.move(to: CGPoint(x: 495, y: y))
            grooves.addLine(to: CGPoint(x: 530, y: y))
        }
        for x in [315.0, 330.0, 345.0] {
            grooves.move(to: CGPoint(x: x, y: 571))
            grooves.addLine(to: CGPoint(x: x, y: 591))
        }
        stroke(grooves, 0x285F55, width: 5, opacity: 0.75)
    }

    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

func generateIcons() throws {
    let manager = FileManager.default
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let temporary = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let iconset = temporary.appendingPathComponent("AppIcon.iconset")
    let resources = root.appendingPathComponent("Resources")
    let assets = root.appendingPathComponent("assets")

    defer { try? manager.removeItem(at: temporary) }
    for directory in [iconset, resources, assets] {
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    for points in [16, 32, 128, 256, 512] {
        for multiplier in [1, 2] {
            let suffix = multiplier == 2 ? "@2x" : ""
            let file = iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
            try drawIcon(size: points * multiplier, to: file)
        }
    }

    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", "-o", resources.appendingPathComponent("AppIcon.icns").path, iconset.path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else {
        throw NSError(domain: "iconutil", code: Int(iconutil.terminationStatus))
    }
    try drawIcon(size: 512, to: assets.appendingPathComponent("icon-preview.png"))
}

try generateIcons()
