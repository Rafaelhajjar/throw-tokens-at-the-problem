import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    var status: NSStatusItem!
    var home: NSWindow!
    var work: NSWindow!
    var overlays: [NSWindow] = []
    var sample: NSWindow?
    var lastExternal: NSRunningApplication?
    var activationObserver: NSObjectProtocol?
    var isTargeting = false
    var isDemo = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        lastExternal = NSWorkspace.shared.frontmostApplication
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
                self?.lastExternal = app
            }
        model.onArm = { [weak self] in self?.arm(demo: false) }
        model.onDemo = { [weak self] in self?.showSample() }
        model.onHome = { [weak self] in self?.showHome() }
        model.onQuit = { NSApp.terminate(nil) }
        model.onRestart = { [weak self] in self?.restart() }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = status.button {
            button.image = coinImage(size: 20)
            button.title = " Throw Tokens"
            button.font = .systemFont(ofSize: 12, weight: .medium)
            button.toolTip = "Throw Tokens at the Problem"
            button.target = self
            button.action = #selector(toggleHome)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        home = makeWindow(title: "Throw Tokens at the Problem", size: CGSize(width: 430, height: 690), content: HomeView(model: model))
        home.isMovableByWindowBackground = true
        home.level = .floating
        work = makeWindow(title: "Throw Tokens · Codex handoff", size: CGSize(width: 940, height: 700), content: WorkView(model: model), resizable: true)
        work.delegate = self
        if CommandLine.arguments.contains("--demo-review") {
            prepareDemoReview()
        } else {
            showHome(center: true)
        }
    }
    func makeWindow<Content: View>(title: String, size: CGSize, content: Content, resizable: Bool = false) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable]
        if resizable { style.insert(.resizable) }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: content)
        window.backgroundColor = NSColor(calibratedRed: 0.97, green: 0.96, blue: 0.93, alpha: 1)
        window.center()
        return window
    }
    @objc func toggleHome() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Throw Tokens at the Problem", action: #selector(openHome), keyEquivalent: "")
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q")
            for item in menu.items { item.target = self }
            status.menu = menu
            status.button?.performClick(nil)
            status.menu = nil
            return
        }
        if isTargeting { cancelTarget(); return }
        if model.runner != nil { showWork(); return }
        if home.isVisible { home.orderOut(nil) }
        else { showHome() }
    }
    @objc func openHome() { showHome() }
    @objc func quit() { NSApp.terminate(nil) }
    func restart() {
        guard model.runner == nil else { showWork(); return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error { self.model.error = "Could not restart: \(error.localizedDescription)"; self.showHome() }
                else { NSApp.terminate(nil) }
            }
        }
    }
    func showHome(center: Bool = false) {
        guard model.runner == nil else { showWork(); return }
        work?.orderOut(nil)
        model.phase = "home"
        home.setContentSize(CGSize(width: 430, height: model.error.isEmpty ? 690 : 850))
        if center { home.center() }
        else if let button = status.button, let frame = button.window?.frame, let screen = button.window?.screen {
            let x = min(max(frame.maxX - home.frame.width, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - home.frame.width - 8)
            home.setFrameTopLeftPoint(CGPoint(x: x, y: screen.visibleFrame.maxY - 8))
        }
        home.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func showWork() {
        home.orderOut(nil)
        sample?.orderOut(nil)
        work.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func arm(demo: Bool) {
        guard model.runner == nil else { showWork(); return }
        guard !isTargeting else { return }
        model.error = ""
        // Let the native capture operation determine access when the user clicks.
        // Never block targeting on the legacy CGPreflight permission cache.
        isDemo = demo
        isTargeting = true
        home.orderOut(nil)
        work.orderOut(nil)
        for screen in NSScreen.screens {
            let window = TargetWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.setFrame(screen.frame, display: false)
            window.isOpaque = false
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let view = TargetView(frame: CGRect(origin: .zero, size: screen.frame.size), count: model.pile.count)
            view.onTarget = { [weak self] point in self?.picked(point, screen: screen) }
            view.onCancel = { [weak self] in self?.cancelTarget() }
            window.contentView = view
            window.makeFirstResponder(view)
            window.orderFrontRegardless()
            overlays.append(window)
        }
        overlays.first?.makeKey()
        NSApp.activate(ignoringOtherApps: true)
    }
    func clearOverlays() {
        for window in overlays { window.orderOut(nil); window.close() }
        overlays.removeAll()
        NSCursor.arrow.set()
    }
    func cancelTarget() {
        isTargeting = false
        clearOverlays()
        sample?.orderOut(nil)
        if model.target != nil && model.phase != "home" { showWork() } else { showHome() }
    }
    func picked(_ point: CGPoint, screen: NSScreen) {
        guard isTargeting else { return }
        isTargeting = false
        clearOverlays()
        let demo = isDemo
        let app = lastExternal
        let quartzTop = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let crop = ScreenCapture.crop(around: point, screen: screen.frame)
        let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
        let screenFrame = screen.frame
        let job: URL
        do { job = try model.newJob() }
        catch { model.error = error.localizedDescription; showHome(); return }
        let destination = job.appendingPathComponent("target.png")
        // Give WindowServer one frame to remove the targeting overlay before capturing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self else { return }
            let (element, title) = demo ? ("Sample JavaScript error", "Example · a very solvable problem") :
                ScreenCapture.accessibility(at: point, quartzTop: quartzTop, app: app)
            Task { @MainActor in
                do {
                    if demo { try ScreenCapture.demo(to: destination) }
                    else { try await ScreenCapture.capture(rect: crop, quartzTop: quartzTop, screen: screenFrame, displayID: displayID, destination: destination) }
                    let text = demo ? "TypeError: Cannot read properties of undefined\nconst names = users.map(user => user.name)\nusers hasn't loaded yet." :
                        await Task.detached(priority: .userInitiated) { ScreenCapture.recognize(destination) }.value
                    let context = TargetContext(app: demo ? "Sample" : (app?.localizedName ?? "Unknown app"),
                        window: title, element: element, text: text, imageURL: destination,
                        point: demo ? CGPoint(x: 430, y: 280) : point,
                        imageRect: demo ? CGRect(x: 0, y: 0, width: 860, height: 540) : crop, isDemo: demo)
                    self.model.accept(context, job: job)
                    self.animate(point: point, screen: screen) { self.showWork() }
                } catch {
                    self.model.error = ScreenCapture.failureMessage(error)
                    self.showHome()
                }
            }
        }
    }
    func animate(point: CGPoint, screen: NSScreen, completion: @escaping () -> Void) {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(screen.frame, display: false)
        window.isOpaque = false
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .screenSaver
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = ThrowView(frame: CGRect(origin: .zero, size: screen.frame.size),
                             target: CGPoint(x: point.x - screen.frame.minX, y: point.y - screen.frame.minY), count: model.pile.count)
        window.contentView = view
        overlays = [window]
        view.completion = { [weak self] in self?.clearOverlays(); completion() }
        window.orderFrontRegardless()
    }
    func showSample() {
        guard model.runner == nil else { showWork(); return }
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ThrowTokens-sample-\(UUID().uuidString).png")
            try ScreenCapture.demo(to: url)
            let image = NSImage(contentsOf: url)!
            try? FileManager.default.removeItem(at: url)
            sample = makeWindow(title: "Sample problem · click the error to throw", size: CGSize(width: 860, height: 540),
                                content: Image(nsImage: image).resizable().frame(width: 860, height: 540))
            sample?.makeKeyAndOrderFront(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.arm(demo: true) }
        } catch { model.error = error.localizedDescription; showHome() }
    }
    func prepareDemoReview() {
        do {
            let job = try model.newJob()
            let url = job.appendingPathComponent("target.png")
            try ScreenCapture.demo(to: url)
            model.accept(TargetContext(app: "Sample", window: "Example · a very solvable problem", element: "Sample JavaScript error",
                text: "TypeError: Cannot read properties of undefined\nconst names = users.map(user => user.name)", imageURL: url,
                point: CGPoint(x: 430, y: 280), imageRect: CGRect(x: 0, y: 0, width: 860, height: 540), isDemo: true), job: job)
            showWork()
        } catch { model.error = error.localizedDescription; showHome() }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.cancel()
        clearOverlays()
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--self-test") { SelfTest.run(); return }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
