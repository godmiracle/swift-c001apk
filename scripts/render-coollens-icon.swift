// 生成与设计稿相同的 1024×1024 全不透明图标；由系统应用圆角遮罩。
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let width = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: width, height: width, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
context.translateBy(x: 0, y: CGFloat(width))
context.scaleBy(x: 1, y: -1)
let gradient = CGGradient(colorsSpace: space, colors: [color(0x072D32), color(0x128D77)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 1024, y: 1024),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
context.setStrokeColor(color(0xF5FAF6))
context.setLineWidth(76)
context.setLineCap(.round)
context.setLineJoin(.round)

let bubble = CGMutablePath()
bubble.move(to: CGPoint(x: 727, y: 361))
bubble.addCurve(to: CGPoint(x: 505, y: 242), control1: CGPoint(x:680,y:287),control2:CGPoint(x:598,y:242))
bubble.addCurve(to: CGPoint(x:230,y:499),control1:CGPoint(x:353,y:242),control2:CGPoint(x:230,y:357))
bubble.addCurve(to: CGPoint(x:334,y:700),control1:CGPoint(x:230,y:580),control2:CGPoint(x:268,y:652))
bubble.addLine(to: CGPoint(x:317,y:805))
bubble.addLine(to: CGPoint(x:444,y:757))
bubble.addCurve(to: CGPoint(x:505,y:762),control1:CGPoint(x:464,y:761),control2:CGPoint(x:484,y:762))
bubble.addCurve(to: CGPoint(x:727,y:648),control1:CGPoint(x:596,y:762),control2:CGPoint(x:679,y:718))
context.addPath(bubble)
context.strokePath()
context.setLineWidth(58)
context.move(to: CGPoint(x:442,y:427))
context.addLine(to: CGPoint(x:616,y:427))
context.move(to: CGPoint(x:442,y:543))
context.addLine(to: CGPoint(x:566,y:543))
context.strokePath()
context.setFillColor(color(0xA5F7B6))
context.fillEllipse(in: CGRect(x:675,y:450,width:108,height:108))
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(destination))
