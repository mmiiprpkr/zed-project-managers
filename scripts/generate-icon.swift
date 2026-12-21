import AppKit
import CoreGraphics

let output = CommandLine.arguments[1]
let sizes = [16, 32, 128, 256, 512]
func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255)/255, green: CGFloat((hex >> 8) & 255)/255,
            blue: CGFloat(hex & 255)/255, alpha: 1)
}
func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}
func draw(_ context: CGContext) {
    context.saveGState()
    let background = rounded(CGRect(x: 72, y: 72, width: 880, height: 880), 200)
    context.addPath(background)
    context.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [color(0x25375D), color(0x10182D)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 110, y: 940), end: CGPoint(x: 900, y: 80), options: [])
    context.restoreGState()
    context.setShadow(offset: CGSize(width: 0, height: -18), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
    context.setFillColor(color(0x318AA5))
    context.addPath(rounded(CGRect(x: 214, y: 285, width: 590, height: 435), 48))
    context.fillPath()
    context.setShadow(offset: .zero, blur: 0)
    context.setFillColor(color(0x5CD2D1))
    context.addPath(rounded(CGRect(x: 220, y: 624, width: 250, height: 116), 35))
    context.fillPath()
    let front = CGMutablePath()
    front.move(to: CGPoint(x: 207, y: 571))
    front.addLine(to: CGPoint(x: 786, y: 620))
    front.addQuadCurve(to: CGPoint(x: 830, y: 576), control: CGPoint(x: 839, y: 626))
    front.addLine(to: CGPoint(x: 780, y: 307))
    front.addQuadCurve(to: CGPoint(x: 741, y: 273), control: CGPoint(x: 772, y: 273))
    front.addLine(to: CGPoint(x: 265, y: 273))
    front.addQuadCurve(to: CGPoint(x: 223, y: 306), control: CGPoint(x: 229, y: 273))
    front.closeSubpath()
    context.saveGState()
    context.addPath(front)
    context.clip()
    let face = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [color(0x80F1DB), color(0x31A7C3)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(face, start: CGPoint(x: 250, y: 640), end: CGPoint(x: 750, y: 240), options: [])
    context.restoreGState()
    context.setStrokeColor(color(0x173B55))
    context.setLineWidth(24)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: 465, y: 485))
    context.addLine(to: CGPoint(x: 418, y: 441))
    context.addLine(to: CGPoint(x: 465, y: 397))
    context.move(to: CGPoint(x: 550, y: 485))
    context.addLine(to: CGPoint(x: 597, y: 441))
    context.addLine(to: CGPoint(x: 550, y: 397))
    context.strokePath()
}
for base in sizes {
    for scale in 1...2 {
        let pixels = base * scale
        let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
            bytesPerRow: pixels * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: CGFloat(pixels)/1024, y: CGFloat(pixels)/1024)
        draw(ctx)
        let image = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        let suffix = scale == 2 ? "@2x" : ""
        let file = "\(output)/icon_\(base)x\(base)\(suffix).png"
        try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    }
}
