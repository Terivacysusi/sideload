// Run from the repository root with macOS Swift before building the app.
import CoreGraphics
import Foundation
import ImageIO

let output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("App/Assets.xcassets/AppIcon.appiconset/Icon.png")
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                       bytesPerRow: 4096, space: rgb,
                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
canvas.translateBy(x: 0, y: 1024)
canvas.scaleBy(x: 1, y: -1)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let channels: [CGFloat] = [CGFloat((hex >> 16) & 255) / 255,
                               CGFloat((hex >> 8) & 255) / 255,
                               CGFloat(hex & 255) / 255, alpha]
    return CGColor(colorSpace: rgb, components: channels)!
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
}

func sky(_ start: CGPoint, _ end: CGPoint, _ colors: [CGColor]) {
    canvas.drawLinearGradient(gradient(colors), start: start, end: end,
                              options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func glow(_ center: CGPoint, _ radius: CGFloat, _ hex: Int, _ alpha: CGFloat) {
    canvas.drawRadialGradient(gradient([color(hex, alpha), color(hex, 0)]),
                              startCenter: center, startRadius: 0, endCenter: center,
                              endRadius: radius, options: [])
}

// A low horizon behind the sun. The edges extend under the system icon mask.
sky(.zero, CGPoint(x: 440, y: 1040), [color(0x061F2C), color(0x0A535B), color(0x062935)])
glow(CGPoint(x: 782, y: 545), 730, 0x1EDBC1, 0.62)
glow(CGPoint(x: 358, y: 436), 470, 0xFFC173, 0.26)
canvas.saveGState()
canvas.addEllipse(in: CGRect(x: 202, y: 190, width: 366, height: 366))
canvas.clip()
sky(CGPoint(x: 385, y: 190), CGPoint(x: 385, y: 556), [color(0xFFE7A6), color(0xFFAF58)])
canvas.restoreGState()

let ridge = CGMutablePath()
ridge.move(to: CGPoint(x: 0, y: 460))
ridge.addCurve(to: CGPoint(x: 421, y: 555), control1: CGPoint(x: 168, y: 425), control2: CGPoint(x: 298, y: 513))
ridge.addCurve(to: CGPoint(x: 1024, y: 352), control1: CGPoint(x: 656, y: 635), control2: CGPoint(x: 780, y: 390))
ridge.addLine(to: CGPoint(x: 1024, y: 1024))
ridge.addLine(to: CGPoint(x: 0, y: 1024))
ridge.closeSubpath()
canvas.saveGState()
canvas.addPath(ridge)
canvas.clip()
sky(CGPoint(x: 290, y: 460), CGPoint(x: 566, y: 970), [color(0x115459), color(0x051F2C)])
glow(CGPoint(x: 955, y: 771), 536, 0x099F95, 0.55)
canvas.restoreGState()

// A single continuous cream stroke, narrowing as it rises to the right.
let tick = CGMutablePath()
tick.move(to: CGPoint(x: 166, y: 557))
tick.addCurve(to: CGPoint(x: 233, y: 507), control1: CGPoint(x: 141, y: 519), control2: CGPoint(x: 188, y: 478))
tick.addCurve(to: CGPoint(x: 425, y: 658), control1: CGPoint(x: 296, y: 545), control2: CGPoint(x: 369, y: 609))
tick.addCurve(to: CGPoint(x: 831, y: 255), control1: CGPoint(x: 515, y: 522), control2: CGPoint(x: 690, y: 344))
tick.addCurve(to: CGPoint(x: 859, y: 288), control1: CGPoint(x: 859, y: 237), control2: CGPoint(x: 883, y: 262))
tick.addCurve(to: CGPoint(x: 486, y: 792), control1: CGPoint(x: 692, y: 470), control2: CGPoint(x: 597, y: 606))
tick.addCurve(to: CGPoint(x: 373, y: 800), control1: CGPoint(x: 461, y: 834), control2: CGPoint(x: 404, y: 838))
tick.addCurve(to: CGPoint(x: 166, y: 557), control1: CGPoint(x: 304, y: 716), control2: CGPoint(x: 235, y: 642))
tick.closeSubpath()
canvas.addPath(tick)
canvas.setFillColor(color(0xFFF9E8))
canvas.fillPath()

guard let image = canvas.makeImage(),
      let png = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil)
else { fatalError("Cannot create Dayframe icon") }
CGImageDestinationAddImage(png, image, nil)
precondition(CGImageDestinationFinalize(png), "Cannot write Dayframe icon")
