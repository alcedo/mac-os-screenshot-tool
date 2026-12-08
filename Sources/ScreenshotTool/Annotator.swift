import AppKit

struct Screenshot {
    let image: CGImage
    let scale: CGFloat

    var size: CGSize {
        CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    }

    func render(_ annotations: [Annotation]) -> CGImage {
        let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        for annotation in annotations {
            annotation.draw(in: context)
        }
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()!
    }
}

enum Annotation {
    case arrow(from: CGPoint, to: CGPoint, color: NSColor)
    case text(String, at: CGPoint, color: NSColor)

    static let font = NSFont.systemFont(ofSize: 20, weight: .semibold)

    fileprivate func draw(in context: CGContext) {
        switch self {
        case let .arrow(from, to, color):
            let angle = atan2(to.y - from.y, to.x - from.x)
            let wings = [angle - .pi / 7, angle + .pi / 7].map {
                CGPoint(x: to.x - 18 * cos($0), y: to.y - 18 * sin($0))
            }
            let shaftEnd = CGPoint(x: (wings[0].x + wings[1].x) / 2, y: (wings[0].y + wings[1].y) / 2)
            context.setStrokeColor(color.cgColor)
            context.setFillColor(color.cgColor)
            context.setLineWidth(4)
            context.setLineCap(.round)
            context.strokeLineSegments(between: [from, shaftEnd])
            context.addLines(between: [to] + wings)
            context.fillPath()
        case let .text(string, at, color):
            NSAttributedString(string: string, attributes: [.font: Self.font, .foregroundColor: color]).draw(at: at)
        }
    }
}
