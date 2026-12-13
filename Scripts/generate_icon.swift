import AppKit
import CoreGraphics
import Foundation

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colors = [
        CGColor(red: 0.07, green: 0.11, blue: 0.24, alpha: 1.0),
        CGColor(red: 0.11, green: 0.18, blue: 0.38, alpha: 1.0),
        CGColor(red: 0.05, green: 0.08, blue: 0.18, alpha: 1.0)
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: s * 0.2, y: s),
        end: CGPoint(x: s * 0.85, y: 0),
        options: []
    )

    let glowColors = [
        CGColor(red: 0.22, green: 0.62, blue: 1.0, alpha: 0.32),
        CGColor(red: 0.22, green: 0.62, blue: 1.0, alpha: 0.0)
    ] as CFArray
    let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: s * 0.5, y: s * 0.52),
        startRadius: s * 0.04,
        endCenter: CGPoint(x: s * 0.5, y: s * 0.52),
        endRadius: s * 0.42,
        options: []
    )

    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
    ctx.setLineWidth(max(1, s * 0.014))
    ctx.strokePath()
    ctx.restoreGState()

    ctx.saveGState()
    let center = CGPoint(x: s * 0.5, y: s * 0.49)
    let arcRadius = s * 0.255
    ctx.addArc(center: center, radius: arcRadius, startAngle: 0.04 * .pi, endAngle: 0.96 * .pi, clockwise: false)
    ctx.setStrokeColor(CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 0.96))
    ctx.setLineWidth(s * 0.068)
    ctx.setLineCap(.round)
    ctx.strokePath()

    let cupWidth = s * 0.135
    let cupHeight = s * 0.245
    let cupY = s * 0.295
    let leftCup = CGRect(x: center.x - arcRadius - cupWidth * 0.48, y: cupY, width: cupWidth, height: cupHeight)
    let rightCup = CGRect(x: center.x + arcRadius - cupWidth * 0.52, y: cupY, width: cupWidth, height: cupHeight)

    for cup in [leftCup, rightCup] {
        let cupPath = CGPath(roundedRect: cup, cornerWidth: cupWidth * 0.48, cornerHeight: cupWidth * 0.48, transform: nil)
        ctx.addPath(cupPath)
        ctx.setFillColor(CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 0.96))
        ctx.fillPath()
    }

    let barHeights: [CGFloat] = [0.09, 0.16, 0.22, 0.14, 0.10]
    let barWidth = s * 0.032
    let barGap = s * 0.026
    let totalBarsWidth = CGFloat(barHeights.count) * barWidth + CGFloat(barHeights.count - 1) * barGap
    let startX = center.x - totalBarsWidth / 2.0
    let baseY = s * 0.39

    for (idx, hFactor) in barHeights.enumerated() {
        let bh = s * hFactor
        let bx = startX + CGFloat(idx) * (barWidth + barGap)
        let by = baseY - bh / 2.0 + s * 0.03
        let barRect = CGRect(x: bx, y: by, width: barWidth, height: bh)
        let barPath = CGPath(roundedRect: barRect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.addPath(barPath)
        ctx.setFillColor(CGColor(red: 0.30, green: 0.78, blue: 1.0, alpha: 0.95))
        ctx.fillPath()
    }
    ctx.restoreGState()

    let image = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: image)
    return rep.representation(using: .png, properties: [:])!
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/OpenFlowBar.iconset"
let fm = FileManager.default
try? fm.removeItem(atPath: outDir)
try fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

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

for (name, px) in specs {
    let data = renderIcon(size: px)
    try data.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
}
print("Generated iconset at \(outDir)")
