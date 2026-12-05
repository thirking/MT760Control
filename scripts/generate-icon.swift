#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ rgb: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat((rgb >> 16) & 255) / 255,
        green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255,
        alpha: alpha
    )
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
    let r = min(radius, width / 2, height / 2)
    return CGPath(
        roundedRect: CGRect(x: x, y: y, width: width, height: height),
        cornerWidth: r,
        cornerHeight: r,
        transform: nil
    )
}

/// Maps normalized top-down Rapoo MT760 coordinates [0..1] into the 1024x1024 icon canvas,
/// optically centered inside the 820x820 macOS squircle plate.
private func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
    let scale: CGFloat = 790
    return CGPoint(
        x: 512 + (nx - 0.512) * scale,
        y: 512 + (ny - 0.4985) * scale
    )
}

private func makePlatePath() -> CGPath {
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
    return plate
}

/// Distilled outer contour of the Rapoo MT760: angled front edge, flowing right flank,
/// tapered palm heel, and prominent ergonomic left thumb wing.
private func makeMouseContour() -> CGPath {
    let mouse = CGMutablePath()
    mouse.move(to: pt(0.486, 0.093))
    // Top front edge sloping gently down-right
    mouse.addCurve(to: pt(0.716, 0.140), control1: pt(0.580, 0.096), control2: pt(0.662, 0.114))
    // Right-front corner turning down into right flank
    mouse.addCurve(to: pt(0.753, 0.248), control1: pt(0.740, 0.155), control2: pt(0.750, 0.194))
    // Right flank sweeping through widest point
    mouse.addCurve(to: pt(0.759, 0.625), control1: pt(0.761, 0.365), control2: pt(0.766, 0.515))
    // Lower-right tapering smoothly into rounded bottom heel
    mouse.addCurve(to: pt(0.538, 0.904), control1: pt(0.752, 0.788), control2: pt(0.664, 0.904))
    // Bottom heel sweeping up-left into thumb-wing diagonal
    mouse.addCurve(to: pt(0.285, 0.742), control1: pt(0.438, 0.904), control2: pt(0.358, 0.816))
    // Lower-left thumb-wing corner turning up
    mouse.addCurve(to: pt(0.246, 0.635), control1: pt(0.258, 0.714), control2: pt(0.250, 0.680))
    // Left thumb-wing outer edge
    mouse.addCurve(to: pt(0.238, 0.488), control1: pt(0.241, 0.580), control2: pt(0.236, 0.530))
    // Upper-left thumb-wing shoulder corner
    mouse.addCurve(to: pt(0.282, 0.423), control1: pt(0.240, 0.453), control2: pt(0.254, 0.437))
    // Angled thumb-wing shoulder rising to left button outer flank
    mouse.addCurve(to: pt(0.382, 0.371), control1: pt(0.318, 0.404), control2: pt(0.356, 0.385))
    // Left button outer edge rising gently upward
    mouse.addCurve(to: pt(0.409, 0.146), control1: pt(0.389, 0.296), control2: pt(0.399, 0.204))
    // Top-left corner rounding smoothly back to top-left peak
    mouse.addCurve(to: pt(0.486, 0.093), control1: pt(0.417, 0.107), control2: pt(0.445, 0.092))
    mouse.closeSubpath()
    return mouse
}

func drawIcon(size: Int, to url: URL) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    context.translateBy(x: 0, y: CGFloat(size))
    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: -scale)

    func fillGradient(
        _ path: CGPath,
        _ stops: [(UInt32, CGFloat, CGFloat)],
        from: CGPoint,
        to: CGPoint
    ) {
        let colors = stops.map { color($0.0, alpha: $0.1) } as CFArray
        let locations = stops.map { $0.2 }
        let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations)!
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(
            gradient,
            start: from,
            end: to,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        context.restoreGState()
    }

    func stroke(
        _ path: CGPath,
        _ rgb: UInt32,
        width: CGFloat,
        opacity: CGFloat = 1,
        join: CGLineJoin = .round,
        cap: CGLineCap = .round
    ) {
        context.setStrokeColor(color(rgb, alpha: opacity))
        context.setLineWidth(width)
        context.setLineCap(cap)
        context.setLineJoin(join)
        context.addPath(path)
        context.strokePath()
    }

    // 1. Background squircle plate (deep anodized titanium-slate)
    let plate = makePlatePath()
    fillGradient(
        plate,
        [(0x343B45, 1, 0.0), (0x1E232B, 1, 0.52), (0x12161C, 1, 1.0)],
        from: CGPoint(x: 240, y: 102),
        to: CGPoint(x: 784, y: 922)
    )

    // Subtle studio radial sheen behind upper-center of the mouse
    context.saveGState()
    context.addPath(plate)
    context.clip()
    let glow = CGGradient(
        colorsSpace: space,
        colors: [color(0x6D8094, alpha: 0.16), color(0x6D8094, alpha: 0.0)] as CFArray,
        locations: [0.0, 1.0]
    )!
    context.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: 525, y: 390),
        startRadius: 10,
        endCenter: CGPoint(x: 525, y: 450),
        endRadius: 430,
        options: []
    )
    context.restoreGState()

    // Crisp hairline rim on the squircle plate
    if size >= 32 {
        context.saveGState()
        context.addPath(plate)
        context.clip()
        stroke(plate, 0xB8C7D6, width: 6, opacity: 0.24)
        context.restoreGState()
    }

    // 2. Mouse silhouette base (subtle translucent matte shell with soft lift shadow)
    let mouse = makeMouseContour()
    context.saveGState()
    if size >= 64 {
        context.setShadow(
            offset: CGSize(width: 0, height: -14 * scale),
            blur: 28 * scale,
            color: color(0x05070A, alpha: 0.65)
        )
    }
    context.setFillColor(color(0x1C2128, alpha: 1))
    context.addPath(mouse)
    context.fillPath()
    context.restoreGState()

    fillGradient(
        mouse,
        [(0x3E4753, 1, 0.0), (0x2B323C, 1, 0.55), (0x1F252D, 1, 1.0)],
        from: pt(0.36, 0.12),
        to: pt(0.68, 0.88)
    )

    // 3. Interior layers clipped cleanly to the mouse silhouette
    context.saveGState()
    context.addPath(mouse)
    context.clip()

    // Subtle tonal recess for the sculpted thumb wing on the left
    let thumbZone = CGMutablePath()
    thumbZone.move(to: pt(0.20, 0.36))
    thumbZone.addLine(to: pt(0.382, 0.371))
    thumbZone.addLine(to: pt(0.379, 0.443))
    thumbZone.addLine(to: pt(0.424, 0.418))
    thumbZone.addLine(to: pt(0.424, 0.720))
    thumbZone.addLine(to: pt(0.320, 0.840))
    thumbZone.addLine(to: pt(0.20, 0.800))
    thumbZone.closeSubpath()
    fillGradient(
        thumbZone,
        [(0x0E1217, 0.32, 0.0), (0x0E1217, 0.12, 0.75), (0x0E1217, 0.0, 1.0)],
        from: pt(0.424, 0.50),
        to: pt(0.24, 0.78)
    )

    // Recessed main scroll wheel slot (drawn before seam lines so the well border stays crisp)
    let wellTopLeft = pt(0.545, 0.197)
    let wellBottomRight = pt(0.601, 0.348)
    let wellRect = CGRect(
        x: wellTopLeft.x,
        y: wellTopLeft.y,
        width: wellBottomRight.x - wellTopLeft.x,
        height: wellBottomRight.y - wellTopLeft.y
    )
    let wellFill = rounded(wellRect.minX, wellRect.minY, wellRect.width, wellRect.height, wellRect.width * 0.34)
    context.setFillColor(color(0x11151B, alpha: 0.92))
    context.addPath(wellFill)
    context.fillPath()

    // Extracted signature MT760 internal seam lines (Y-chevron + closed button panels)
    let seamWidth: CGFloat = size <= 16 ? 18 : (size <= 32 ? 13 : (size <= 64 ? 9.5 : 8.0))
    let seamOpacity: CGFloat = size <= 32 ? 0.90 : 0.84

    let seams = CGMutablePath()
    // Center vertical split between left & right primary buttons
    seams.move(to: pt(0.573, 0.092))
    seams.addLine(to: pt(0.573, 0.197))

    // Left primary button lower-left corner continuing down from shoulder junction to meet chevron
    seams.move(to: pt(0.382, 0.371))
    seams.addLine(to: pt(0.379, 0.443))
    // Left chevron diagonal up-right into scroll wheel well
    seams.addLine(to: pt(0.545, 0.346))
    seams.addLine(to: pt(0.545, 0.214))
    seams.addCurve(
        to: pt(0.573, 0.197),
        control1: pt(0.545, 0.202),
        control2: pt(0.557, 0.197)
    )
    seams.addCurve(
        to: pt(0.601, 0.214),
        control1: pt(0.589, 0.197),
        control2: pt(0.601, 0.202)
    )
    seams.addLine(to: pt(0.601, 0.352))
    // Right chevron diagonal down-right to right-button outer seam
    seams.addLine(to: pt(0.735, 0.463))

    // Right button outer seam curving up parallel to the right flank
    if size >= 32 {
        seams.addCurve(
            to: pt(0.734, 0.305),
            control1: pt(0.736, 0.415),
            control2: pt(0.736, 0.360)
        )
        seams.addCurve(
            to: pt(0.726, 0.168),
            control1: pt(0.733, 0.250),
            control2: pt(0.730, 0.205)
        )
    }

    stroke(seams, 0xDCE5EE, width: seamWidth, opacity: seamOpacity)

    // Secondary sculpted thumb-shelf step line alongside side scroll wheel
    if size >= 64 {
        let shelf = CGMutablePath()
        shelf.move(to: pt(0.424, 0.418))
        shelf.addLine(to: pt(0.424, 0.680))
        stroke(shelf, 0xBAC7D4, width: 5.5, opacity: 0.38)
    }

    context.restoreGState()

    // 4. Primary outer silhouette contour (crisp architectural linework)
    let contourWidth: CGFloat = size <= 16 ? 26 : (size <= 32 ? 19 : (size <= 64 ? 14 : 11.5))
    stroke(mouse, 0xF0F4F8, width: contourWidth, opacity: 0.95)

    // 5. Top main scroll wheel (machined aluminum cylinder with horizontal knurl)
    let wheelTopLeft = pt(0.553, 0.210)
    let wheelBottomRight = pt(0.593, 0.330)
    let wheelRect = CGRect(
        x: wheelTopLeft.x,
        y: wheelTopLeft.y,
        width: wheelBottomRight.x - wheelTopLeft.x,
        height: wheelBottomRight.y - wheelTopLeft.y
    )
    let mainWheel = rounded(
        wheelRect.minX,
        wheelRect.minY,
        wheelRect.width,
        wheelRect.height,
        wheelRect.width * 0.42
    )
    fillGradient(
        mainWheel,
        [(0xF5F8FB, 1, 0.0), (0xC9D3DE, 1, 0.50), (0x8D9AA8, 1, 1.0)],
        from: CGPoint(x: wheelRect.midX, y: wheelRect.minY),
        to: CGPoint(x: wheelRect.midX, y: wheelRect.maxY)
    )
    if size >= 64 {
        let grooves = CGMutablePath()
        let count = 5
        for i in 1...count {
            let t = CGFloat(i) / CGFloat(count + 1)
            let y = wheelRect.minY + wheelRect.height * t
            grooves.move(to: CGPoint(x: wheelRect.minX + 5, y: y))
            grooves.addLine(to: CGPoint(x: wheelRect.maxX - 5, y: y))
        }
        stroke(grooves, 0x394450, width: 3.6, opacity: 0.62)
    }

    // 6. Thumb side scroll wheel (signature Hall-effect aluminum drum with vertical ribs)
    let sideTopLeft = pt(0.335, 0.500)
    let sideBottomRight = pt(0.399, 0.604)
    let sideRect = CGRect(
        x: sideTopLeft.x,
        y: sideTopLeft.y,
        width: sideBottomRight.x - sideTopLeft.x,
        height: sideBottomRight.y - sideTopLeft.y
    )
    let sideRecess = rounded(
        sideRect.minX - 6,
        sideRect.minY - 6,
        sideRect.width + 12,
        sideRect.height + 12,
        15
    )
    context.setFillColor(color(0x11151B, alpha: 0.92))
    context.addPath(sideRecess)
    context.fillPath()
    if size >= 64 {
        stroke(sideRecess, 0xC8D4E0, width: 4.5, opacity: 0.45)
    }

    let sideWheel = rounded(
        sideRect.minX,
        sideRect.minY,
        sideRect.width,
        sideRect.height,
        11
    )
    fillGradient(
        sideWheel,
        [(0x8996A4, 1, 0.0), (0xEFF4F8, 1, 0.45), (0x98A5B3, 1, 1.0)],
        from: CGPoint(x: sideRect.minX, y: sideRect.midY),
        to: CGPoint(x: sideRect.maxX, y: sideRect.midY)
    )
    if size >= 64 {
        let ribs = CGMutablePath()
        let count = 4
        for i in 1...count {
            let t = CGFloat(i) / CGFloat(count + 1)
            let x = sideRect.minX + sideRect.width * t
            ribs.move(to: CGPoint(x: x, y: sideRect.minY + 7))
            ribs.addLine(to: CGPoint(x: x, y: sideRect.maxY - 7))
        }
        stroke(ribs, 0x394450, width: 3.6, opacity: 0.58)
    }

    // 7. Center DPI pill button & subtle status indicator dot
    if size >= 64 {
        let ledCenter = pt(0.573, 0.368)
        let ledGlow = CGGradient(
            colorsSpace: space,
            colors: [color(0x6CE2D6, alpha: 0.55), color(0x6CE2D6, alpha: 0.0)] as CFArray,
            locations: [0.0, 1.0]
        )!
        context.drawRadialGradient(
            ledGlow,
            startCenter: ledCenter,
            startRadius: 1,
            endCenter: ledCenter,
            endRadius: 20,
            options: []
        )
        let ledDot = CGPath(
            ellipseIn: CGRect(x: ledCenter.x - 5.5, y: ledCenter.y - 5.5, width: 11, height: 11),
            transform: nil
        )
        context.setFillColor(color(0x7CF0E4, alpha: 0.96))
        context.addPath(ledDot)
        context.fillPath()

        let dpiTL = pt(0.563, 0.396)
        let dpiBR = pt(0.583, 0.452)
        let dpiRect = CGRect(
            x: dpiTL.x,
            y: dpiTL.y,
            width: dpiBR.x - dpiTL.x,
            height: dpiBR.y - dpiTL.y
        )
        let dpiRecess = rounded(
            dpiRect.minX - 4,
            dpiRect.minY - 4,
            dpiRect.width + 8,
            dpiRect.height + 8,
            10
        )
        context.setFillColor(color(0x11151B, alpha: 0.85))
        context.addPath(dpiRecess)
        context.fillPath()

        let dpiButton = rounded(
            dpiRect.minX,
            dpiRect.minY,
            dpiRect.width,
            dpiRect.height,
            dpiRect.width * 0.45
        )
        fillGradient(
            dpiButton,
            [(0xE8EEF4, 1, 0.0), (0x9BA7B4, 1, 1.0)],
            from: CGPoint(x: dpiRect.midX, y: dpiRect.minY),
            to: CGPoint(x: dpiRect.midX, y: dpiRect.maxY)
        )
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
