import AppKit
import Testing
@testable import ScreenshotTool

private let width = 200
private let height = 100
private let white: [UInt8] = [255, 255, 255]

private func bitmapContext(data: UnsafeMutableRawPointer? = nil) -> CGContext {
    CGContext(
        data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

private func whiteShot() -> Screenshot {
    let context = bitmapContext()
    context.setFillColor(.white)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return Screenshot(image: context.makeImage()!, scale: 2)
}

private struct Pixels {
    private var bytes = [UInt8](repeating: 0, count: width * height * 4)

    init(_ image: CGImage) {
        bytes.withUnsafeMutableBytes {
            bitmapContext(data: $0.baseAddress).draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    func rgb(_ x: Int, _ y: Int) -> [UInt8] {
        let offset = ((height - 1 - y) * width + x) * 4
        return Array(bytes[offset..<offset + 3])
    }

    var changed: [(x: Int, y: Int)] {
        (0..<height).flatMap { y in (0..<width).map { (x: $0, y: y) } }.filter { rgb($0.x, $0.y) != white }
    }
}

private func isRed(_ rgb: [UInt8]) -> Bool {
    rgb[0] > 200 && rgb[1] < 60 && rgb[2] < 60
}

@Test func renderKeepsNativePixelSize() {
    let shot = whiteShot()
    let image = shot.render([
        .arrow(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 90, y: 40), color: .red),
        .text("Hi", at: CGPoint(x: 5, y: 5), color: .blue),
    ])
    #expect(shot.size == CGSize(width: 100, height: 50))
    #expect(image.width == 200)
    #expect(image.height == 100)
}

@Test func arrowIsBurnedInAtPointCoordinates() {
    let image = whiteShot().render([.arrow(from: CGPoint(x: 10, y: 25), to: CGPoint(x: 90, y: 25), color: .red)])
    let pixels = Pixels(image)
    #expect(isRed(pixels.rgb(100, 50)))
    #expect(isRed(pixels.rgb(100, 53)))
    #expect(isRed(pixels.rgb(176, 50)))
    #expect(isRed(pixels.rgb(160, 56)))
    #expect(pixels.rgb(100, 20) == white)
    #expect(pixels.rgb(20, 90) == white)
}

@Test func textIsBurnedInNearItsOrigin() {
    let image = whiteShot().render([.text("Hi", at: CGPoint(x: 20, y: 10), color: .blue)])
    let changed = Pixels(image).changed
    #expect(!changed.isEmpty)
    let minX = changed.map(\.x).min() ?? 0
    let minY = changed.map(\.y).min() ?? 0
    #expect((38...50).contains(minX))
    #expect((20...40).contains(minY))
}
