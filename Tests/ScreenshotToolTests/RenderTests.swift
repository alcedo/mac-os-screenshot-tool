import AppKit
import Testing
@testable import ScreenshotTool

private let white: [UInt8] = [255, 255, 255]
private let blue: [UInt8] = [0, 0, 255]

private func bitmapContext(_ width: Int, _ height: Int, data: UnsafeMutableRawPointer? = nil) -> CGContext {
    CGContext(
        data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

private func shot(_ rgb: [UInt8] = white) -> Screenshot {
    let context = bitmapContext(200, 100)
    context.setFillColor(red: CGFloat(rgb[0]) / 255, green: CGFloat(rgb[1]) / 255, blue: CGFloat(rgb[2]) / 255, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
    return Screenshot(image: context.makeImage()!, scale: 2)
}

private struct Pixels {
    let width: Int
    let height: Int
    private var bytes: [UInt8]

    init(_ image: CGImage) {
        let (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes {
            bitmapContext(width, height, data: $0.baseAddress).draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        (self.width, self.height, self.bytes) = (width, height, bytes)
    }

    func rgb(_ x: Int, _ y: Int) -> [UInt8] {
        let offset = ((height - 1 - y) * width + x) * 4
        return Array(bytes[offset..<offset + 3])
    }

    func changed(from background: [[UInt8]] = [white]) -> [(x: Int, y: Int)] {
        (0..<height).flatMap { y in (0..<width).map { (x: $0, y: y) } }.filter { !background.contains(rgb($0.x, $0.y)) }
    }
}

private func isRed(_ rgb: [UInt8]) -> Bool {
    rgb[0] > 200 && rgb[1] < 60 && rgb[2] < 60
}

@Test func renderKeepsNativePixelSize() {
    let shot = shot()
    let (image, rect) = shot.render([
        .arrow(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 90, y: 40), color: .red),
        .text("Hi", at: CGPoint(x: 5, y: 5), color: .blue),
    ])
    #expect(shot.size == CGSize(width: 100, height: 50))
    #expect(image.width == 200)
    #expect(image.height == 100)
    #expect(rect == CGRect(x: 0, y: 0, width: 100, height: 50))
}

@Test func arrowIsBurnedInAtPointCoordinates() {
    let pixels = Pixels(shot().render([.arrow(from: CGPoint(x: 10, y: 25), to: CGPoint(x: 90, y: 25), color: .red)]).image)
    #expect(isRed(pixels.rgb(100, 50)))
    #expect(isRed(pixels.rgb(100, 53)))
    #expect(isRed(pixels.rgb(176, 50)))
    #expect(isRed(pixels.rgb(160, 56)))
    #expect(pixels.rgb(100, 20) == white)
    #expect(pixels.rgb(20, 90) == white)
}

@Test func textIsBurnedInNearItsOrigin() {
    let changed = Pixels(shot().render([.text("Hi", at: CGPoint(x: 20, y: 10), color: .blue)]).image).changed()
    #expect(!changed.isEmpty)
    let minX = changed.map(\.x).min() ?? 0
    let minY = changed.map(\.y).min() ?? 0
    #expect((38...50).contains(minX))
    #expect((20...40).contains(minY))
}

@Test func arrowFromOutsideGrowsTheImageWithWhiteRoom() {
    let (image, rect) = shot(blue).render([.arrow(from: CGPoint(x: -40, y: 25), to: CGPoint(x: 50, y: 25), color: .red)])
    let pixels = Pixels(image)
    #expect(pixels.height == 100)
    #expect(pixels.width > 200 + 84)
    #expect(rect.size == CGSize(width: CGFloat(pixels.width) / 2, height: 50))
    #expect(rect.maxX == 100)

    let left = pixels.width - 200
    for (x, y) in [(left, 0), (left, 99), (left + 199, 0), (left + 199, 99), (left + 150, 50)] {
        #expect(pixels.rgb(x, y) == blue)
    }
    #expect(pixels.changed(from: [white, blue]).allSatisfy { $0.x <= left + 100 && (30...70).contains($0.y) })
    for (x, y) in [(left - 1, 0), (left - 1, 99), (0, 50), (left - 90, 50)] {
        #expect(pixels.rgb(x, y) == white)
    }
    for x in [left - 76, left - 20, left + 20, left + 90] {
        #expect(isRed(pixels.rgb(x, 50)))
    }
}

@Test func rectangleIsBurnedInAsAnOutline() {
    let rectangle = Annotation.rectangle(CGRect(x: 20, y: 10, width: 60, height: 30), color: .red)
    let pixels = Pixels(shot().render([rectangle]).image)
    for (x, y) in [(40, 50), (160, 50), (100, 20), (100, 80), (37, 50), (43, 50)] {
        #expect(isRed(pixels.rgb(x, y)))
    }
    for (x, y) in [(100, 50), (48, 50), (152, 72), (30, 50), (170, 50), (100, 10), (100, 90)] {
        #expect(pixels.rgb(x, y) == white)
    }
}

@Test func rectangleOutsideGrowsTheImage() {
    let rectangle = Annotation.rectangle(CGRect(x: 80, y: 30, width: 60, height: 50), color: .red)
    let (image, rect) = shot(blue).render([rectangle])
    let pixels = Pixels(image)
    #expect(rect.minX == 0 && rect.minY == 0)
    #expect(rect.maxX > 140 && rect.maxY > 80)
    #expect(pixels.rgb(0, 0) == blue)
    #expect(pixels.rgb(199, 99) == blue)
    #expect(pixels.rgb(200, 99) == white)
    #expect(pixels.rgb(199, 100) == white)
    #expect(isRed(pixels.rgb(280, 120)))
    #expect(isRed(pixels.rgb(220, 160)))
    #expect(pixels.rgb(220, 120) == white)
}

@Test func rectangleDragsInAnyDirectionAndShiftMakesASquare() {
    func rect(to: CGPoint, square: Bool) -> CGRect? {
        guard case let .rectangle(rect, _) = Annotation.rectangle(
            from: CGPoint(x: 50, y: 50), to: to, square: square, color: .red
        ) else { return nil }
        return rect
    }
    #expect(rect(to: CGPoint(x: 90, y: 60), square: false) == CGRect(x: 50, y: 50, width: 40, height: 10))
    #expect(rect(to: CGPoint(x: 20, y: 10), square: false) == CGRect(x: 20, y: 10, width: 30, height: 40))
    #expect(rect(to: CGPoint(x: 90, y: 60), square: true) == CGRect(x: 50, y: 50, width: 40, height: 40))
    #expect(rect(to: CGPoint(x: 40, y: 20), square: true) == CGRect(x: 20, y: 20, width: 30, height: 30))
    #expect(rect(to: CGPoint(x: 90, y: 30), square: true) == CGRect(x: 50, y: 10, width: 40, height: 40))
}

@Test func paletteOffersFiveDistinctColors() {
    let colors = AnnotationColor.palette.map(\.color)
    #expect(colors.count == 5)
    #expect(Set(colors).count == 5)
    #expect(Set(AnnotationColor.palette.map(\.name)).count == 5)
    for (index, color) in colors.enumerated() {
        #expect(AnnotationColor.paletteIndex(of: color) == index)
    }
    let nearlyBlue = NSColor(srgbRed: 0.0005, green: 0.4805, blue: 0.9995, alpha: 1)
    #expect(AnnotationColor.paletteIndex(of: nearlyBlue) == 3)
    #expect(AnnotationColor.paletteIndex(of: NSColor(srgbRed: 0.5, green: 0, blue: 0.5, alpha: 1)) == nil)
}

@Test func textOutsideIsCapturedWhole() {
    let (image, rect) = shot(blue).render([.text("Hi", at: CGPoint(x: -60, y: -40), color: .red)])
    let pixels = Pixels(image)
    #expect(rect.minX < -60 && rect.minY < -40)
    #expect(rect.maxX == 100 && rect.maxY == 50)

    let left = pixels.width - 200
    let bottom = pixels.height - 100
    #expect(pixels.rgb(left, bottom) == blue)
    #expect(pixels.rgb(left - 1, bottom) == white)
    #expect(pixels.rgb(left, bottom - 1) == white)
    let ink = pixels.changed(from: [white, blue])
    #expect(!ink.isEmpty)
    #expect(ink.allSatisfy { $0.x > 0 && $0.y > 0 && $0.x < left && $0.y < bottom })
}
