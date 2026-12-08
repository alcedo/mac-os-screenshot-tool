import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit

@MainActor
final class CaptureOverlay {
    private var windows: [NSWindow] = []
    private let onFinish: (Screenshot?) -> Void

    init(onFinish: @escaping (Screenshot?) -> Void) {
        self.onFinish = onFinish
        Task { await show() }
    }

    private func show() async {
        do {
            let displays = try await SCShareableContent.current.displays
            for screen in NSScreen.screens {
                let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
                guard let display = displays.first(where: { $0.displayID == id }) else { continue }
                let config = SCStreamConfiguration()
                config.width = Int(CGFloat(display.width) * screen.backingScaleFactor)
                config.height = Int(CGFloat(display.height) * screen.backingScaleFactor)
                config.showsCursor = false
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                windows.append(makeWindow(screen, image))
            }
        } catch {
            showAlert("Capture failed", error.localizedDescription)
            return finish(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        for window in windows {
            window.orderFrontRegardless()
            if window.frame.contains(NSEvent.mouseLocation) {
                window.makeKey()
            }
        }
    }

    private func makeWindow(_ screen: NSScreen, _ image: CGImage) -> NSWindow {
        let window = OverlayWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.contentView = SelectionView(image: image) { [weak self] in self?.finish($0) }
        window.makeFirstResponder(window.contentView)
        return window
    }

    private func finish(_ screenshot: Screenshot?) {
        for window in windows {
            window.orderOut(nil)
        }
        windows.removeAll()
        onFinish(screenshot)
    }
}

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    private let image: CGImage
    private let onFinish: (Screenshot?) -> Void
    private var anchor = CGPoint.zero
    private var selection = CGRect.zero {
        didSet { needsDisplay = true }
    }

    init(image: CGImage, onFinish: @escaping (Screenshot?) -> Void) {
        self.image = image
        self.onFinish = onFinish
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.draw(image, in: bounds)
        context.addRect(bounds)
        context.addRect(selection)
        context.setFillColor(NSColor(white: 0, alpha: 0.4).cgColor)
        context.fillPath(using: .evenOdd)
        guard !selection.isEmpty else { return }
        context.setStrokeColor(.white)
        context.stroke(selection)
    }

    override func mouseDown(with event: NSEvent) {
        anchor = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        selection = CGRect(
            x: min(anchor.x, point.x), y: min(anchor.y, point.y),
            width: abs(point.x - anchor.x), height: abs(point.y - anchor.y)
        ).intersection(bounds)
    }

    override func mouseUp(with event: NSEvent) {
        let scale = CGFloat(image.width) / bounds.width
        let pixels = CGRect(
            x: selection.minX * scale, y: (bounds.height - selection.maxY) * scale,
            width: selection.width * scale, height: selection.height * scale
        ).integral
        guard selection.width >= 1, selection.height >= 1, let cropped = image.cropping(to: pixels) else { return }
        onFinish(Screenshot(image: cropped, scale: scale))
    }

    override func keyDown(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape {
            onFinish(nil)
        } else {
            super.keyDown(with: event)
        }
    }
}
