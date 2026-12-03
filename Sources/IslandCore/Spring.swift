import Foundation

public struct DampedSpring: Equatable, Sendable {
    public var value: Double
    public var velocity: Double
    public var stiffness: Double
    public var damping: Double

    public init(value: Double, velocity: Double = 0, stiffness: Double = 280, damping: Double = 26) {
        self.value = value
        self.velocity = velocity
        self.stiffness = stiffness
        self.damping = damping
    }

    public mutating func step(toward target: Double, dt: Double) {
        var remaining = min(max(dt, 0), 0.1)
        let slice = 1.0 / 120.0
        while remaining > 0 {
            let step = min(slice, remaining)
            let acceleration = -stiffness * (value - target) - damping * velocity
            velocity += acceleration * step
            value += velocity * step
            remaining -= step
        }
    }

    public mutating func snap(to target: Double) {
        value = target
        velocity = 0
    }

    public func settled(toward target: Double, epsilon: Double = 0.35, velocityEpsilon: Double = 12) -> Bool {
        abs(value - target) < epsilon && abs(velocity) < velocityEpsilon
    }
}

public struct SpringRect: Equatable, Sendable {
    public var x: DampedSpring
    public var y: DampedSpring
    public var width: DampedSpring
    public var height: DampedSpring
    public var target: IslandRect

    public init(value: IslandRect, stiffness: Double = 280, damping: Double = 26) {
        x = DampedSpring(value: value.x, stiffness: stiffness, damping: damping)
        y = DampedSpring(value: value.y, stiffness: stiffness, damping: damping)
        width = DampedSpring(value: value.width, stiffness: stiffness, damping: damping)
        height = DampedSpring(value: value.height, stiffness: stiffness, damping: damping)
        target = value
    }

    public mutating func setTarget(_ rect: IslandRect) {
        target = rect
    }

    public mutating func snap(to rect: IslandRect) {
        target = rect
        x.snap(to: rect.x)
        y.snap(to: rect.y)
        width.snap(to: rect.width)
        height.snap(to: rect.height)
    }

    public mutating func step(dt: Double) -> IslandRect {
        x.step(toward: target.x, dt: dt)
        y.step(toward: target.y, dt: dt)
        width.step(toward: target.width, dt: dt)
        height.step(toward: target.height, dt: dt)
        return IslandRect(x: x.value, y: y.value, width: width.value, height: height.value)
    }

    public func settled() -> Bool {
        x.settled(toward: target.x)
            && y.settled(toward: target.y)
            && width.settled(toward: target.width)
            && height.settled(toward: target.height)
    }
}
