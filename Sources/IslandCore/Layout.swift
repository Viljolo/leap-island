import Foundation

public struct IslandRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public func contains(_ px: Double, _ py: Double) -> Bool {
        px >= x && px < x + width && py >= y && py < y + height
    }
}

public enum IslandChrome {
    public static let compactWidth = 336.0
    public static let compactHeight = 44.0
    public static let hoverWidth = 360.0
    public static let hoverHeight = 50.0
    public static let expandedWidth = 420.0
    public static let expandedHeight = 580.0
    /// How far the pill overlaps the menu bar on a notched display, so it tucks into the notch.
    public static let notchOverlap = 12.0
    public static let menuGap = 6.0
    public static let edgeMargin = 8.0
}

public enum IslandLayout {
    /// Screen coordinates use a bottom-left origin, matching AppKit.
    /// The top edge stays put when the panel grows, so the dropdown opens downward.
    /// On a notch the top overlaps the menu bar. On other displays the pill sits just below it.
    public static func frame(
        screenX: Double,
        screenY: Double,
        screenWidth: Double,
        screenHeight: Double,
        menuBarHeight: Double,
        hasNotch: Bool,
        expanded: Bool,
        hovering: Bool
    ) -> IslandRect {
        let grow = hovering && !expanded
        let contentWidth = expanded
            ? IslandChrome.expandedWidth
            : (grow ? IslandChrome.hoverWidth : IslandChrome.compactWidth)
        let contentHeight = expanded
            ? IslandChrome.expandedHeight
            : (grow ? IslandChrome.hoverHeight : IslandChrome.compactHeight)
        let bar = max(0, menuBarHeight)
        let top = screenY + screenHeight
        let inset = hasNotch ? max(0, bar - IslandChrome.notchOverlap) : bar + IslandChrome.menuGap
        let available = max(1, top - inset - screenY - IslandChrome.edgeMargin)
        let height = min(contentHeight, available)
        let width = min(contentWidth, max(1, screenWidth - 16))
        let x = screenX + (screenWidth - width) / 2
        let y = top - inset - height
        return IslandRect(x: x, y: y, width: width, height: height)
    }
}
