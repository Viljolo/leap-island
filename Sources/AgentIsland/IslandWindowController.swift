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
final class IslandWindowController: NSObject {
    private let model: IslandModel
    private let panel = IslandPanel()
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
        guard model.settings.islandVisible else {
            panel.orderOut(nil)
            catcher?.orderOut(nil)
            wasExpanded = false
            return
        }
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
        guard model.settings.islandVisible, !model.expanded else { return }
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
            hovering: hovering
        )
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
