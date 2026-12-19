#!/usr/bin/env swift  // Draws Appaint's original app icon with Core Graphics and writes every size the macOS
// AppIcon set needs. Usage: swift scripts/make-icon.swift <AppIcon.appiconset dir>
import AppKit
import CoreGraphics

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "App/Resources/Assets.xcassets/AppIcon.appiconset")
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, a])!
}

func draw(_ ctx: CGContext, _ s: CGFloat) {
    // Coordinates are in a 1024 grid (y up), scaled to the target size.
    ctx.scaleBy(x: s / 1024, y: s / 1024)
    // macOS icon grid: 824×824 squircle centered, with a soft shadow.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
    ctx.addPath(squircle)
    ctx.setFillColor(color(0x1E5BD8))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let bg = CGGradient(colorsSpace: space, colors: [color(0x3FA9F5), color(0x2457D6), color(0x5B2FC9)] as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 200, y: 924), end: CGPoint(x: 824, y: 100), options: [])

    // A tilted white canvas sheet.
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 520)
    ctx.rotate(by: -0.12)
    let sheet = CGRect(x: -270, y: -215, width: 540, height: 430)
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: color(0x000000, 0.3))
    ctx.addPath(CGPath(roundedRect: sheet, cornerWidth: 26, cornerHeight: 26, transform: nil))
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)

    // Three overlapping brush swooshes in primary colors.
    func swoosh(_ c: CGColor, _ y: CGFloat, _ amp: CGFloat, _ w: CGFloat) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -200, y: y))
        p.addCurve(to: CGPoint(x: 200, y: y + 20), control1: CGPoint(x: -90, y: y + amp), control2: CGPoint(x: 80, y: y - amp))
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(.round)
        ctx.strokePath()
    }
    swoosh(color(0xF5B700), 95, 110, 64)
    swoosh(color(0xE8384F), 0, 130, 64)
    swoosh(color(0x19A974), -95, 110, 64)
    ctx.restoreGState()

    // A pencil crossing the lower right corner.
    ctx.saveGState()
    ctx.translateBy(x: 690, y: 300)
    ctx.rotate(by: 0.78)
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: color(0x000000, 0.35))
    let shaft = CGRect(x: -48, y: -40, width: 96, height: 330)
    ctx.setFillColor(color(0xFFB020))
    ctx.fill(shaft)
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setFillColor(color(0xE89A10))
    ctx.fill(CGRect(x: 16, y: -40, width: 32, height: 330))
    ctx.setFillColor(color(0xF2D3A8))
    let tip = CGMutablePath()
    tip.move(to: CGPoint(x: -48, y: -40))
    tip.addLine(to: CGPoint(x: 48, y: -40))
    tip.addLine(to: CGPoint(x: 0, y: -150))
    tip.closeSubpath()
    ctx.addPath(tip)
    ctx.fillPath()
    let lead = CGMutablePath()
    lead.move(to: CGPoint(x: -17, y: -111))
    lead.addLine(to: CGPoint(x: 17, y: -111))
    lead.addLine(to: CGPoint(x: 0, y: -150))
    lead.closeSubpath()
    ctx.addPath(lead)
    ctx.setFillColor(color(0x333333))
    ctx.fillPath()
    ctx.setFillColor(color(0xF07C9C))
    ctx.fill(CGRect(x: -48, y: 290, width: 96, height: 50))
    ctx.setFillColor(color(0xC9CED6))
    ctx.fill(CGRect(x: -48, y: 262, width: 96, height: 32))
    ctx.restoreGState()
    ctx.restoreGState()
}

struct Entry {
    let size: Int
    let scale: Int
}
let entries = [16, 32, 128, 256, 512].flatMap { [Entry(size: $0, scale: 1), Entry(size: $0, scale: 2)] }
var images: [[String: String]] = []
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for e in entries {
    let px = e.size * e.scale
    let ctx = CGContext(
        data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx, CGFloat(px))
    let name = "icon_\(e.size)x\(e.size)\(e.scale == 2 ? "@2x" : "").png"
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent(name))
    images.append(["idiom": "mac", "size": "\(e.size)x\(e.size)", "scale": "\(e.scale)x", "filename": name])
}
let json: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]).write(to: outDir.appendingPathComponent("Contents.json"))
print("Wrote \(entries.count) icons to \(outDir.path)")
