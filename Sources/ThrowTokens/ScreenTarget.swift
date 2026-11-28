import AppKit
import ApplicationServices
import Vision
import ScreenCaptureKit
import UniformTypeIdentifiers

func coinImage(size: CGFloat = 64) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let circle = NSBezierPath(ovalIn: NSRect(x: 3, y: 3, width: size - 6, height: size - 6))
    NSColor(calibratedRed: 0.96, green: 0.40, blue: 0.17, alpha: 1).setFill()
    circle.fill()
    NSColor(calibratedRed: 0.46, green: 0.18, blue: 0.08, alpha: 1).setStroke()
    circle.lineWidth = max(1, size / 32)
    circle.stroke()
    let rim = NSBezierPath(ovalIn: NSRect(x: size * 0.15, y: size * 0.15, width: size * 0.7, height: size * 0.7))
    NSColor(calibratedRed: 1, green: 0.77, blue: 0.46, alpha: 1).setStroke()
    rim.lineWidth = max(1, size / 42)
    rim.stroke()
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: size * 0.32, weight: .heavy),
        .foregroundColor: NSColor(calibratedRed: 0.28, green: 0.14, blue: 0.07, alpha: 1)
    ]
    let mark = "✳" as NSString
    let textSize = mark.size(withAttributes: attributes)
    mark.draw(at: CGPoint(x: (size - textSize.width) / 2, y: (size - textSize.height) / 2), withAttributes: attributes)
    image.unlockFocus()
    return image
}

enum ScreenCapture {
    static func crop(around point: CGPoint, screen: CGRect) -> CGRect {
        let width = min(CGFloat(860), screen.width)
        let height = min(CGFloat(540), screen.height)
        return CGRect(x: min(max(point.x - width / 2, screen.minX), screen.maxX - width),
                      y: min(max(point.y - height / 2, screen.minY), screen.maxY - height),
                      width: width, height: height)
    }
    static func accessibility(at point: CGPoint, quartzTop: CGFloat, app: NSRunningApplication?) -> (String, String) {
        guard AXIsProcessTrusted() else { return ("Accessibility unavailable; using screenshot and OCR.", "") }
        var hit: AXUIElement?
        AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(quartzTop - point.y), &hit)
        func attribute(_ element: AXUIElement, _ key: CFString) -> String {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, key, &value) == .success else { return "" }
            return (value as? String).map { String($0.prefix(4000)) } ?? ""
        }
        var details: [String] = []
        if let hit {
            let role = attribute(hit, kAXRoleAttribute as CFString)
            let subrole = attribute(hit, kAXSubroleAttribute as CFString)
            details.append(role)
            if subrole != kAXSecureTextFieldSubrole as String {
                for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXSelectedTextAttribute] {
                    let text = attribute(hit, key as CFString)
                    if !text.isEmpty { details.append(text) }
                }
            }
        }
        var title = ""
        if let app {
            let ax = AXUIElementCreateApplication(app.processIdentifier)
            var window: CFTypeRef?
            if AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &window) == .success,
               let window, CFGetTypeID(window) == AXUIElementGetTypeID() {
                title = attribute(unsafeBitCast(window, to: AXUIElement.self), kAXTitleAttribute as CFString)
            }
        }
        return (details.filter { !$0.isEmpty }.joined(separator: "\n"), title)
    }
    static func recognize(_ url: URL) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(url: url).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        } catch { return "OCR unavailable: \(error.localizedDescription)" }
    }
    static func quartzRect(_ rect: CGRect, top: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
    }
    static func displayLocalRect(_ rect: CGRect, screen: CGRect) -> CGRect {
        CGRect(x: rect.minX - screen.minX, y: screen.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
    static func capture(rect: CGRect, quartzTop: CGFloat, screen: CGRect, displayID: CGDirectDisplayID, destination: URL) async throws {
        // Use the app's own permission identity. A subprocess can be attributed to
        // a different responsible process, and a legacy preflight result can be stale.
        let image: CGImage
        if #available(macOS 15.2, *) {
            image = try await SCScreenshotManager.captureImage(in: quartzRect(rect, top: quartzTop))
        } else {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                throw NSError(domain: "ThrowTokens", code: 2, userInfo: [NSLocalizedDescriptionKey: "The selected display is no longer connected. Pick the target again."])
            }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.sourceRect = displayLocalRect(rect, screen: screen)
            config.width = Int(rect.width * CGFloat(filter.pointPixelScale))
            config.height = Int(rect.height * CGFloat(filter.pointPixelScale))
            config.showsCursor = false
            image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
        guard let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "ThrowTokens", code: 3, userInfo: [NSLocalizedDescriptionKey: "Could not create the screen crop file."])
        }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else {
            throw NSError(domain: "ThrowTokens", code: 4, userInfo: [NSLocalizedDescriptionKey: "Could not save the screen crop."])
        }
    }
    static func failureMessage(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == SCStreamErrorDomain && ns.code == -3801 {
            return "macOS denied screen capture for this build. If Screen Recording is already on, click Restart app first. If it still fails, remove the old Throw Tokens entry in Screen Recording settings, add this app again, and restart it."
        }
        return "Screen capture failed (\(ns.domain), \(ns.code)): \(ns.localizedDescription)"
    }
    static func demo(to url: URL) throws {
        let image = NSImage(size: NSSize(width: 860, height: 540))
        image.lockFocus()
        NSColor(calibratedWhite: 0.96, alpha: 1).setFill()
        NSBezierPath(rect: CGRect(x: 0, y: 0, width: 860, height: 540)).fill()
        NSColor(calibratedWhite: 0.14, alpha: 1).setFill()
        NSBezierPath(roundedRect: CGRect(x: 30, y: 30, width: 800, height: 480), xRadius: 18, yRadius: 18).fill()
        let lines: [(String, CGFloat, CGFloat, NSColor)] = [
            ("a very solvable problem", 450, 16, .lightGray),
            ("TypeError", 365, 42, .systemOrange),
            ("Cannot read properties of undefined", 310, 25, .white),
            ("const names = users.map(user => user.name)", 240, 22, .white),
            ("↑ users hasn't loaded yet.", 194, 18, .lightGray),
            ("What if we simply threw some tokens at it?", 85, 17, .lightGray)
        ]
        for (text, y, size, color) in lines {
            (text as NSString).draw(at: CGPoint(x: 65, y: y), withAttributes: [
                .font: NSFont.monospacedSystemFont(ofSize: size, weight: .medium), .foregroundColor: color])
        }
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try png.write(to: url)
    }
}

final class TargetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class TargetView: NSView {
    var onTarget: ((CGPoint) -> Void)?
    var onCancel: (() -> Void)?
    let count: Int
    let tokenCursor = NSCursor(image: coinImage(size: 34), hotSpot: CGPoint(x: 17, y: 17))
    init(frame: CGRect, count: Int) { self.count = count; super.init(frame: frame) }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: tokenCursor) }
    override func cursorUpdate(with event: NSEvent) { tokenCursor.set() }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.035).setFill()
        bounds.fill()
        let hud = CGRect(x: (bounds.width - 440) / 2, y: bounds.height - 108, width: 440, height: 58)
        NSColor(calibratedWhite: 0.10, alpha: 0.95).setFill()
        NSBezierPath(roundedRect: hud, xRadius: 29, yRadius: 29).fill()
        coinImage(size: 32).draw(in: CGRect(x: hud.minX + 16, y: hud.minY + 13, width: 32, height: 32))
        let title = "Throw \(count) token\(count == 1 ? "" : "s") at something."
        (title as NSString).draw(at: CGPoint(x: hud.minX + 60, y: hud.minY + 29), withAttributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.white])
        ("Click to target · Esc to cancel" as NSString).draw(at: CGPoint(x: hud.minX + 60, y: hud.minY + 11), withAttributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.lightGray])
    }
    override func mouseDown(with event: NSEvent) { onTarget?(NSEvent.mouseLocation) }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() }
    }
}

final class ThrowView: NSView {
    let target: CGPoint
    let count: Int
    let start = Date()
    let token = coinImage(size: 42)
    var ticker: Timer?
    var completion: (() -> Void)?
    init(frame: CGRect, target: CGPoint, count: Int) {
        self.target = target; self.count = count
        super.init(frame: frame)
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            self.needsDisplay = true
            if Date().timeIntervalSince(self.start) > 1.25 {
                timer.invalidate(); self.completion?()
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let elapsed = Date().timeIntervalSince(start)
        let origin = CGPoint(x: bounds.width - 90, y: bounds.height - 40)
        for i in 0..<min(count, 20) {
            let t = min(max((elapsed - Double(i) * 0.018) / 0.56, 0), 1)
            if t == 0 { continue }
            let dx = CGFloat((i * 17) % 47 - 23)
            let dy = CGFloat((i * 13) % 37 - 18)
            let end = CGPoint(x: target.x + dx, y: target.y + dy)
            let x = origin.x + (end.x - origin.x) * t
            let y = origin.y + (end.y - origin.y) * t + sin(t * .pi) * 180
            NSGraphicsContext.saveGraphicsState()
            let transform = AffineTransform(translationByX: x, byY: y)
            let ns = NSAffineTransform(transform: transform)
            ns.rotate(byDegrees: CGFloat(t * 540 + Double(i) * 25))
            ns.concat()
            token.draw(in: CGRect(x: -21, y: -21, width: 42, height: 42))
            NSGraphicsContext.restoreGraphicsState()
        }
        if elapsed > 0.50 {
            let t = min((elapsed - 0.50) / 0.65, 1)
            NSColor.systemOrange.withAlphaComponent(1 - t).setStroke()
            let r = 28 + 90 * t
            let ring = NSBezierPath(ovalIn: CGRect(x: target.x - r, y: target.y - r, width: 2*r, height: 2*r))
            ring.lineWidth = 4 * (1 - t); ring.stroke()
            let label = "\(count * 1000) tokens of optimism" as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor.white]
            let width = label.size(withAttributes: attrs).width
            let box = CGRect(x: target.x - width / 2 - 14, y: target.y - 64, width: width + 28, height: 32)
            NSColor.black.withAlphaComponent(0.88).setFill()
            NSBezierPath(roundedRect: box, xRadius: 16, yRadius: 16).fill()
            label.draw(at: CGPoint(x: box.minX + 14, y: box.minY + 8), withAttributes: attrs)
        }
    }
}
