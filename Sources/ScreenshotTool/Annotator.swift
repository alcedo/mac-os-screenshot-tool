import AppKit
import Carbon.HIToolbox

struct Screenshot {
    let image: CGImage
    let scale: CGFloat

    private static let padding: CGFloat = 10

    var size: CGSize {
        CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
    }

    func render(_ annotations: [Annotation]) -> (image: CGImage, rect: CGRect) {
        let toPixels = CGAffineTransform(scaleX: scale, y: scale)
        let shot = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let marks = annotations.reduce(CGRect.null) { $0.union($1.bounds) }.applying(toPixels)
        let canvas = shot.contains(marks)
            ? shot : shot.union(marks.insetBy(dx: -Self.padding * scale, dy: -Self.padding * scale)).integral
        let context = CGContext(
            data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(.white)
        context.fill(CGRect(origin: .zero, size: canvas.size))
        context.translateBy(x: -canvas.minX, y: -canvas.minY)
        context.draw(image, in: shot)
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        for annotation in annotations {
            annotation.draw(in: context)
        }
        NSGraphicsContext.restoreGraphicsState()
        return (context.makeImage()!, canvas.applying(toPixels.inverted()))
    }
}

enum Annotation {
    case arrow(from: CGPoint, to: CGPoint, color: NSColor)
    case text(String, at: CGPoint, color: NSColor)

    static let font = NSFont.systemFont(ofSize: 20, weight: .semibold)

    fileprivate var bounds: CGRect {
        switch self {
        case let .arrow(from, to, _):
            Self.arrowShapes(from, to).reduce(CGRect.null) { $0.union($1.boundingBoxOfPath) }
        case let .text(string, at, color):
            CGRect(origin: at, size: Self.label(string, color).size())
        }
    }

    fileprivate func draw(in context: CGContext) {
        switch self {
        case let .arrow(from, to, color):
            context.setFillColor(color.cgColor)
            for shape in Self.arrowShapes(from, to) {
                context.addPath(shape)
                context.fillPath()
            }
        case let .text(string, at, color):
            Self.label(string, color).draw(at: at)
        }
    }

    private static func arrowShapes(_ from: CGPoint, _ to: CGPoint) -> [CGPath] {
        let angle = atan2(to.y - from.y, to.x - from.x)
        let wings = [angle - .pi / 7, angle + .pi / 7].map {
            CGPoint(x: to.x - 18 * cos($0), y: to.y - 18 * sin($0))
        }
        let shaft = CGMutablePath()
        shaft.addLines(between: [from, CGPoint(x: (wings[0].x + wings[1].x) / 2, y: (wings[0].y + wings[1].y) / 2)])
        let head = CGMutablePath()
        head.addLines(between: [to] + wings)
        return [shaft.copy(strokingWithWidth: 4, lineCap: .round, lineJoin: .miter, miterLimit: 10), head]
    }

    private static func label(_ string: String, _ color: NSColor) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
    }
}

final class AnnotatorWindow: NSWindow {
    private let canvas: Canvas

    init(_ screenshot: Screenshot) {
        canvas = Canvas(screenshot)
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        title = "Screenshot"
        level = .floating
        isReleasedWhenClosed = false
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = canvas.toolPicker
        accessory.layoutAttribute = .trailing
        addTitlebarAccessoryViewController(accessory)

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.screens[0]
        let available = contentRect(forFrameRect: screen.visibleFrame).size
        let room = 2 * Canvas.margin
        contentMinSize = CGSize(width: room + 60, height: room + 60)
        setContentSize(CGSize(
            width: min(screenshot.size.width + room, available.width),
            height: min(screenshot.size.height + room, available.height)
        ))
        contentView = canvas
        setFrameOrigin(CGPoint(x: screen.visibleFrame.midX - frame.width / 2, y: screen.visibleFrame.midY - frame.height / 2))
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, canvas.handleKey(event) { return }
        super.sendEvent(event)
    }
}

private final class Canvas: NSView, NSTextFieldDelegate {
    private enum Tool: Int {
        case arrow, text
    }

    // NSTextField draws its text 2pt in from the left edge of its frame.
    private static let fieldTextInset: CGFloat = 2
    static let margin: CGFloat = 60

    let toolPicker = NSSegmentedControl(labels: ["Arrow", "Text"], trackingMode: .selectOne, target: nil, action: nil)
    private let screenshot: Screenshot
    private let color = AnnotationColor.current
    private var tool = Tool.arrow {
        didSet { toolPicker.selectedSegment = tool.rawValue }
    }
    private var annotations: [Annotation] = [] {
        didSet { needsDisplay = true }
    }
    private var draft: Annotation? {
        didSet { needsDisplay = true }
    }
    private var editor: NSTextField?

    init(_ screenshot: Screenshot) {
        self.screenshot = screenshot
        super.init(frame: .zero)
        toolPicker.selectedSegment = tool.rawValue
        toolPicker.target = self
        toolPicker.action = #selector(pickTool)
        toolPicker.sizeToFit()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let room = 2 * Self.margin
        let zoom = min(1, (newSize.width - room) / screenshot.size.width, (newSize.height - room) / screenshot.size.height)
        setBoundsSize(CGSize(width: newSize.width / zoom, height: newSize.height / zoom))
        setBoundsOrigin(CGPoint(
            x: ((screenshot.size.width - bounds.width) / 2).rounded(),
            y: ((screenshot.size.height - bounds.height) / 2).rounded()
        ))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()
        let (image, rect) = screenshot.render(annotations + [draft].compactMap { $0 })
        NSGraphicsContext.current?.cgContext.draw(image, in: rect)
    }

    func handleKey(_ event: NSEvent) -> Bool {
        if Int(event.keyCode) == kVK_Escape {
            window?.close()
            return true
        }
        switch (event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased()) {
        case (true, "c"):
            window?.makeFirstResponder(nil)
            NSPasteboard.general.clearContents()
            let (image, rect) = screenshot.render(annotations)
            NSPasteboard.general.writeObjects([NSImage(cgImage: image, size: rect.size)])
            window?.close()
        case (true, "z"):
            window?.makeFirstResponder(nil)
            _ = annotations.popLast()
        case (false, "a") where editor == nil:
            tool = .arrow
        case (false, "t") where editor == nil:
            tool = .text
        default:
            return false
        }
        return true
    }

    @objc private func pickTool() {
        tool = Tool(rawValue: toolPicker.selectedSegment) ?? tool
    }

    override func mouseDown(with event: NSEvent) {
        guard editor == nil else {
            window?.makeFirstResponder(nil)
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        switch tool {
        case .arrow:
            draft = .arrow(from: point, to: point, color: color)
        case .text:
            beginText(at: point)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard case let .arrow(from, _, color) = draft else { return }
        draft = .arrow(from: from, to: convert(event.locationInWindow, from: nil), color: color)
    }

    override func mouseUp(with event: NSEvent) {
        if let draft, case let .arrow(from, to, _) = draft, hypot(to.x - from.x, to.y - from.y) > 4 {
            annotations.append(draft)
        }
        draft = nil
    }

    private func beginText(at point: CGPoint) {
        let field = NSTextField(string: "")
        field.font = Annotation.font
        field.textColor = color
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = self
        let height = field.intrinsicContentSize.height
        let y = min(max(point.y - height / 2, bounds.minY), bounds.maxY - height)
        field.frame = CGRect(x: point.x, y: y, width: bounds.maxX - point.x, height: height)
        addSubview(field)
        window?.makeFirstResponder(field)
        editor = field
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = editor else { return }
        editor = nil
        field.removeFromSuperview()
        guard !field.stringValue.isEmpty else { return }
        let origin = CGPoint(x: field.frame.minX + Self.fieldTextInset, y: field.frame.minY)
        annotations.append(.text(field.stringValue, at: origin, color: color))
    }
}
