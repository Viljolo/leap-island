import AppKit
import Combine
import SwiftUI
import IslandCore

enum ScreenLocator {
    struct Geometry {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        var menuBarHeight: Double
        var hasNotch: Bool
    }

    static func current(mouse: NSPoint = NSEvent.mouseLocation) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
    }

    static func geometry(of screen: NSScreen) -> Geometry {
        let menu = max(0, Double(screen.frame.maxY - screen.visibleFrame.maxY))
        let notch = screen.safeAreaInsets.top > 0
            || (screen.auxiliaryTopLeftArea?.width ?? 0) > 0
            || (screen.auxiliaryTopRightArea?.width ?? 0) > 0
        return Geometry(
            x: Double(screen.frame.origin.x),
            y: Double(screen.frame.origin.y),
            width: Double(screen.frame.size.width),
            height: Double(screen.frame.size.height),
            menuBarHeight: menu,
            hasNotch: notch
        )
    }
}

final class IslandPanel: NSPanel {
    var wantsKey = false

    override var canBecomeKey: Bool { wantsKey }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 336, height: 44),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 2)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        animationBehavior = .none
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
    }

    var onUserDrag: ((NSPoint) -> Void)?
    var onUserDragEnded: (() -> Void)?
    private var dragOrigin: NSPoint?
    private var mouseStart: NSPoint?
    private var dragging = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let inHeader = event.locationInWindow.y >= frame.height - 52
            if inHeader {
                dragOrigin = frame.origin
                mouseStart = NSEvent.mouseLocation
                dragging = false
            } else {
                dragOrigin = nil
                mouseStart = nil
                dragging = false
            }
        case .leftMouseDragged:
            if let dragOrigin, let mouseStart {
                let mouse = NSEvent.mouseLocation
                let dx = mouse.x - mouseStart.x
                let dy = mouse.y - mouseStart.y
                if dragging || hypot(dx, dy) > 5 {
                    dragging = true
                    onUserDrag?(NSPoint(x: dragOrigin.x + dx, y: dragOrigin.y + dy))
                    return
                }
            }
        case .leftMouseUp:
            if dragging {
                dragging = false
                onUserDragEnded?()
                return
            }
            dragOrigin = nil
            mouseStart = nil
        default:
            break
        }
        super.sendEvent(event)
    }
}

final class DismissPanel: NSPanel {
    var onDismiss: () -> Void = {}

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        contentView = NSView()
    }

    override func mouseDown(with event: NSEvent) { onDismiss() }
    override func rightMouseDown(with event: NSEvent) { onDismiss() }
    override func otherMouseDown(with event: NSEvent) { onDismiss() }
}

@MainActor
final class IslandWindowController: NSObject, NSWindowDelegate {
    private let model: IslandModel
    private let panel = IslandPanel()
    private var board: NSPanel?
    private var catcher: DismissPanel?
    private var springs = SpringRect(value: IslandRect(x: 0, y: 0, width: 336, height: 44))
    private var displayTimer: Timer?
    private var hoverTimer: Timer?
    private var cancellable: AnyCancellable?
    private var keyMonitor: Any?
    private var anchoredScreen: NSScreen?
    private var wasExpanded = false

    init(model: IslandModel) {
        self.model = model
        super.init()
        let host = NSHostingView(rootView: IslandRootView(model: model))
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        panel.onUserDrag = { [weak self] origin in
            Task { @MainActor in self?.handleDrag(to: origin) }
        }
        panel.onUserDragEnded = { [weak self] in
            Task { @MainActor in self?.endDrag() }
        }
        catcher = DismissPanel()
        catcher?.onDismiss = { [weak self] in
            Task { @MainActor in self?.model.collapse() }
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.model.expanded else { return event }
            if event.keyCode == 53 {
                self.model.collapse()
                return nil
            }
            return event
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        cancellable = model.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.sync(animated: true) }
        }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    func sync(animated: Bool) {
        if model.windowMode {
            panel.orderOut(nil)
            catcher?.orderOut(nil)
            wasExpanded = false
            showBoard()
            return
        }
        board?.orderOut(nil)
        guard model.settings.islandVisible else {
            panel.orderOut(nil)
            catcher?.orderOut(nil)
            wasExpanded = false
            return
        }
        if model.isDragging { return }
        let screen = preferredScreen()
        anchoredScreen = screen
        guard let screen else { return }
        let target = layout(on: screen, expanded: model.expanded, hovering: model.hovering)
        if springs.target != target {
            if animated && !reduceMotion {
                springs.setTarget(target)
                startDisplayTimer()
            } else {
                springs.snap(to: target)
                panel.setFrame(nsRect(target), display: true)
                displayTimer?.invalidate()
                displayTimer = nil
            }
        }
        panel.hasShadow = model.expanded
        updateCatcher()
        showPanel()
    }

    private func tick() {
        updateHover()
        guard model.settings.islandVisible, !model.expanded, !model.windowMode, !model.isDragging else { return }
        if model.settings.pinEnabled { return }
        let next = ScreenLocator.current()
        if next?.frame != anchoredScreen?.frame {
            anchoredScreen = next
            sync(animated: false)
        }
    }

    private func updateHover() {
        guard model.settings.islandVisible, !model.expanded else {
            if model.hovering { model.hovering = false }
            return
        }
        guard let screen = anchoredScreen ?? ScreenLocator.current() else { return }
        let mouse = NSEvent.mouseLocation
        let hoverFrame = layout(on: screen, expanded: false, hovering: true)
        let compactFrame = layout(on: screen, expanded: false, hovering: false)
        let pointX = Double(mouse.x)
        let pointY = Double(mouse.y)
        let inside = model.hovering
            ? hoverFrame.contains(pointX, pointY)
            : compactFrame.contains(pointX, pointY)
        if model.hovering != inside {
            model.hovering = inside
        }
    }

    private func showPanel() {
        let becameExpanded = model.expanded && !wasExpanded
        wasExpanded = model.expanded
        if model.expanded {
            panel.wantsKey = true
            if becameExpanded {
                panel.makeKeyAndOrderFront(nil)
                if #available(macOS 14, *) {
                    NSApp.activate()
                } else {
                    NSApp.activate(ignoringOtherApps: true)
                }
            } else if !panel.isVisible {
                panel.orderFrontRegardless()
            } else {
                panel.orderFrontRegardless()
            }
        } else {
            panel.wantsKey = false
            panel.orderFrontRegardless()
        }
    }

    private func updateCatcher() {
        guard model.expanded, model.settings.islandVisible, let catcher else {
            catcher?.orderOut(nil)
            return
        }
        catcher.setFrame(unionVisibleFrames(), display: false)
        catcher.orderFrontRegardless()
        panel.orderFrontRegardless()
    }

    private func unionVisibleFrames() -> NSRect {
        NSScreen.screens.reduce(into: NSRect.null) { partial, screen in
            partial = partial.union(screen.visibleFrame)
        }
    }

    private func preferredScreen() -> NSScreen? {
        if model.settings.pinEnabled, let x = model.settings.pinnedCenterX, let y = model.settings.pinnedTopY {
            let point = NSPoint(x: x, y: max(0, y - 20))
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
                return screen
            }
        }
        if model.expanded, let anchoredScreen, NSScreen.screens.contains(where: { $0.frame == anchoredScreen.frame }) {
            return NSScreen.screens.first { $0.frame == anchoredScreen.frame }
        }
        return ScreenLocator.current()
    }

    private func layout(on screen: NSScreen, expanded: Bool, hovering: Bool) -> IslandRect {
        let geometry = ScreenLocator.geometry(of: screen)
        return IslandLayout.frame(
            screenX: geometry.x,
            screenY: geometry.y,
            screenWidth: geometry.width,
            screenHeight: geometry.height,
            menuBarHeight: geometry.menuBarHeight,
            hasNotch: geometry.hasNotch,
            expanded: expanded,
            hovering: hovering,
            pinnedCenterX: model.settings.pinEnabled ? model.settings.pinnedCenterX : nil,
            pinnedTopY: model.settings.pinEnabled ? model.settings.pinnedTopY : nil
        )
    }

    private func handleDrag(to origin: NSPoint) {
        var frame = panel.frame
        frame.origin = origin
        if let screen = screenContaining(frame) ?? ScreenLocator.current() {
            let geometry = ScreenLocator.geometry(of: screen)
            let width = Double(frame.width)
            let height = Double(frame.height)
            let center = IslandLayout.clampPinnedCenterX(
                Double(frame.midX),
                screenX: geometry.x,
                screenWidth: geometry.width,
                width: width
            )
            let top = IslandLayout.clampPinnedTopY(
                Double(frame.maxY),
                screenY: geometry.y,
                screenHeight: geometry.height,
                menuBarHeight: geometry.menuBarHeight,
                hasNotch: geometry.hasNotch,
                height: height
            )
            frame.origin.x = center - width / 2
            frame.origin.y = top - height
            model.isDragging = true
            model.pin(centerX: center, topY: top, persist: false)
        } else {
            model.isDragging = true
            model.pin(centerX: Double(frame.midX), topY: Double(frame.maxY), persist: false)
        }
        springs.snap(to: IslandRect(x: Double(frame.origin.x), y: Double(frame.origin.y), width: Double(frame.width), height: Double(frame.height)))
        panel.setFrame(frame, display: true)
    }

    private func endDrag() {
        model.isDragging = false
        if model.settings.pinEnabled {
            model.pin(centerX: model.settings.pinnedCenterX ?? 0, topY: model.settings.pinnedTopY ?? 0, persist: true)
        }
        sync(animated: false)
    }

    private func screenContaining(_ frame: NSRect) -> NSScreen? {
        let mid = NSPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(mid) } ?? ScreenLocator.current()
    }

    private func makeBoard() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 200, y: 120, width: 720, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "Leap Island"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .moveToActiveSpace]
        panel.isOpaque = true
        panel.backgroundColor = NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.02, alpha: 1)
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.titleVisibility = .visible
        panel.titlebarAppearsTransparent = true
        panel.minSize = NSSize(width: 480, height: 420)
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let host = NSHostingView(rootView: IslandRootView(model: model))
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        return panel
    }

    private func ensureBoard() -> NSPanel {
        if let board { return board }
        let created = makeBoard()
        board = created
        return created
    }

    private func showBoard() {
        let board = ensureBoard()
        if let saved = model.savedWindowFrame, screenContaining(saved) != nil {
            board.setFrame(saved, display: true)
        } else if !board.isVisible, let screen = ScreenLocator.current() {
            let frame = board.frame
            let x = screen.visibleFrame.midX - frame.width / 2
            let y = screen.visibleFrame.midY - frame.height / 2
            board.setFrameOrigin(NSPoint(x: x, y: y))
        }
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        board.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSObject === board else { return }
        if model.windowMode {
            model.setWindowMode(false)
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard let board, notification.object as? NSObject === board else { return }
        model.rememberWindowFrame(board.frame)
    }

    func windowDidResize(_ notification: Notification) {
        guard let board, notification.object as? NSObject === board else { return }
        model.rememberWindowFrame(board.frame)
    }

    private func startDisplayTimer() {
        guard displayTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self else {
                    timer.invalidate()
                    return
                }
                let rect = self.springs.step(dt: 1.0 / 60.0)
                self.panel.setFrame(self.nsRect(rect), display: true)
                if self.springs.settled() {
                    self.panel.setFrame(self.nsRect(self.springs.target), display: true)
                    timer.invalidate()
                    self.displayTimer = nil
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        displayTimer = timer
    }

    private func nsRect(_ rect: IslandRect) -> NSRect {
        NSRect(
            x: rect.x.rounded(),
            y: rect.y.rounded(),
            width: max(1, rect.width.rounded()),
            height: max(1, rect.height.rounded())
        )
    }

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    @objc private func screensChanged() {
        sync(animated: false)
    }
}
