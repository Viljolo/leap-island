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
        hovering: Bool,
        pinnedCenterX: Double? = nil,
        pinnedTopY: Double? = nil,
        preferredWidth: Double? = nil,
        preferredHeight: Double? = nil
    ) -> IslandRect {
        let grow = hovering && !expanded
        let contentWidth = preferredWidth ?? (expanded
            ? IslandChrome.expandedWidth
            : (grow ? IslandChrome.hoverWidth : IslandChrome.compactWidth))
        let contentHeight = preferredHeight ?? (expanded
            ? IslandChrome.expandedHeight
            : (grow ? IslandChrome.hoverHeight : IslandChrome.compactHeight))
        let bar = max(0, menuBarHeight)
        let top = screenY + screenHeight
        let inset = hasNotch ? max(0, bar - IslandChrome.notchOverlap) : bar + IslandChrome.menuGap
        let available = max(1, top - inset - screenY - IslandChrome.edgeMargin)
        let height = min(contentHeight, available)
        let width = min(contentWidth, max(1, screenWidth - (IslandChrome.edgeMargin * 2)))
        let minX = screenX + IslandChrome.edgeMargin
        let maxX = screenX + screenWidth - width - IslandChrome.edgeMargin
        let x: Double
        if let center = pinnedCenterX {
            x = min(max(center - width / 2, minX), max(minX, maxX))
        } else {
            x = screenX + (screenWidth - width) / 2
        }
        let defaultTop = top - inset
        let topEdge = pinnedTopY ?? defaultTop
        let minY = screenY + IslandChrome.edgeMargin
        let maxY = defaultTop - height
        let y = min(max(topEdge - height, minY), max(minY, maxY))
        return IslandRect(x: x, y: y, width: width, height: height)
    }

    public static func clampPinnedCenterX(_ value: Double, screenX: Double, screenWidth: Double, width: Double) -> Double {
        let minX = screenX + IslandChrome.edgeMargin + width / 2
        let maxX = screenX + screenWidth - IslandChrome.edgeMargin - width / 2
        return min(max(value, minX), max(minX, maxX))
    }

    public static func clampPinnedTopY(_ value: Double, screenY: Double, screenHeight: Double, menuBarHeight: Double, hasNotch: Bool, height: Double) -> Double {
        let bar = max(0, menuBarHeight)
        let top = screenY + screenHeight
        let inset = hasNotch ? max(0, bar - IslandChrome.notchOverlap) : bar + IslandChrome.menuGap
        let defaultTop = top - inset
        let minTop = screenY + IslandChrome.edgeMargin + height
        return min(max(value, minTop), defaultTop)
    }
}
