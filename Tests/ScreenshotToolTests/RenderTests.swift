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
