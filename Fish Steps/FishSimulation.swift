import SwiftUI
import Combine

enum SwimBehavior {
    case normal
    case eel        // sinuous path near the bottom, body wobble
    case jellyfish  // vertical pulsing, drifts upright in upper water column
    case crawler    // crawls slowly along bottom and sides
    case bottomSwimmer // swims like a fish but stays in the lower water column
}

class FishSimulation: Identifiable {
    let id: String
    let imageName: String
    let behavior: SwimBehavior

    var position: CGPoint = CGPoint(x: 200, y: 400)
    var rotation: Double = 0
    var isFlipped: Bool = false
    var isDead: Bool = false
    // bodyWobble is read by drawFish to add sinusoidal tilt for eels
    var bodyWobble: Double = 0

    private var velocity: CGPoint = .zero
    private var targetPosition: CGPoint?
    private var swimPhase: Double = Double.random(in: 0...(2 * .pi))
    // Per-instance offsets so two eels of the same species don't mirror each other
    private let depthOffset: CGFloat = CGFloat.random(in: -30...30)
    private let phaseSpeed: Double = Double.random(in: 0.014...0.022)

    var maxSpeed: CGFloat = 2.0
    var maxForce: CGFloat = 0.04

    let scale: Double

    init(id: String, imageName: String, speedModifier: Double, scale: Double) {
        self.id = id
        self.imageName = imageName
        let speedVariation = Double.random(in: 0.85...1.15)
        self.maxSpeed = CGFloat(2.0 * speedModifier * speedVariation)
        // Cap max size so large species (whales, sharks) don't dominate the tank,
        // then apply ±15% random variation so multiple fish feel distinct in size.
        let capped = min(scale, 1.5)
        self.scale = capped * Double.random(in: 0.85...1.15)

        if id.contains("eel") || id.contains("moray") {
            behavior = .eel
        } else if id.contains("jelly") {
            behavior = .jellyfish
        } else if id.contains("pleco") || id.contains("catfish") {
            behavior = .bottomSwimmer
        } else if id.contains("crab") || id.contains("shrimp") {
            behavior = .crawler
        } else {
            behavior = .normal
        }

        let randomX = CGFloat.random(in: 80...320)
        let randomY = CGFloat.random(in: 200...500)
        self.position = CGPoint(x: randomX, y: randomY)
    }

    func update(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, gravityX: Double, foodPosition: CGPoint? = nil) {
        if isDead {
            velocity.x *= 0.9
            velocity.y *= 0.9
            let surfaceY = bounds.height - waterLevelFromBottom(position.x)
            if position.y > surfaceY { position.y -= 1.0 } else { position.y = surfaceY }
            position.x += velocity.x
            rotation = .pi
            isFlipped = false
            return
        }

        switch behavior {
        case .eel:
            updateEel(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, gravityX: gravityX, foodPosition: foodPosition)
        case .jellyfish:
            updateJellyfish(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, gravityX: gravityX)
        case .crawler:
            updateCrawler(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, gravityX: gravityX, foodPosition: foodPosition)
        case .normal, .bottomSwimmer:
            updateNormal(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, gravityX: gravityX, foodPosition: foodPosition)
        }
    }

    // MARK: - Normal fish steering
    private func updateNormal(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, gravityX: Double, foodPosition: CGPoint?) {
        invalidateTargetIfAboveSurface(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 40)
        velocity.x += CGFloat(gravityX * 0.12)

        if let food = foodPosition {
            targetPosition = food
        } else if targetPosition == nil || position.distance(to: targetPosition!) < 40 {
            let targetX = CGFloat.random(in: 40...(bounds.width - 40))
            let surfaceY = bounds.height - waterLevelFromBottom(targetX)
            let waterDepth = bounds.height - surfaceY
            if waterDepth > 120 {
                let targetY: CGFloat
                var finalTargetX = targetX
                if behavior == .bottomSwimmer {
                    if Double.random(in: 0...1) < 0.25 {
                        // Occasionally swim up the sides of the tank glass
                        finalTargetX = Bool.random() ? 40 : (bounds.width - 40)
                        targetY = CGFloat.random(in: (surfaceY + 80)...(bounds.height - 40))
                    } else {
                        // Restrict to the bottom 25% of the water column
                        let topLimit = max(surfaceY + 80, bounds.height - (waterDepth * 0.25))
                        targetY = CGFloat.random(in: topLimit...(bounds.height - 30))
                    }
                } else {
                    targetY = CGFloat.random(in: (surfaceY + 80)...(bounds.height - 40))
                }
                targetPosition = CGPoint(x: finalTargetX, y: targetY)
            } else {
                targetPosition = CGPoint(x: bounds.midX, y: bounds.midY)
            }
        }

        steerToward(target: targetPosition)
        clampSpeed()
        position = position + velocity
        applyBounds(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 40, bottomMargin: 50)

        let speed = velocity.length
        if speed > 0.1 {
            rotation = atan2(velocity.y, velocity.x)
            isFlipped = velocity.x < 0
        }
    }

    // MARK: - Eel: slow back-and-forth slither near the bottom
    private func updateEel(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, gravityX: Double, foodPosition: CGPoint?) {
        invalidateTargetIfAboveSurface(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 80)
        // Per-instance phase speed gives each eel its own cycle length
        swimPhase += phaseSpeed

        velocity.x += CGFloat(gravityX * 0.05)

        if let food = foodPosition {
            targetPosition = food
        } else if targetPosition == nil || position.distance(to: targetPosition!) < 60 {
            // Alternate left/right; add a random margin so two eels don't share the same X
            let margin = CGFloat.random(in: 30...80)
            let newX: CGFloat = position.x < bounds.midX
                ? CGFloat.random(in: bounds.width * 0.6...(bounds.width - margin))
                : CGFloat.random(in: margin...(bounds.width * 0.4))
            // depthOffset shifts each eel to its own vertical lane
            let baseY = bounds.height * 0.78 + depthOffset + CGFloat.random(in: -10...10)
            targetPosition = CGPoint(x: newX, y: baseY)
        }

        steerToward(target: targetPosition)

        // Gentle vertical sine wave added to Y velocity only — no perpendicular trickery
        velocity.y += CGFloat(sin(swimPhase) * 0.25)
        // Damp vertical so it doesn't accumulate
        velocity.y *= 0.88

        clampSpeed()
        position = position + velocity
        applyBounds(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 80, bottomMargin: 40)

        // Smooth rotation — interpolate toward velocity angle to prevent snapping
        let speed = velocity.length
        if speed > 0.1 {
            let targetAngle = atan2(velocity.y, velocity.x)
            let diff = shortestAngleDiff(from: rotation, to: Double(targetAngle))
            rotation += diff * 0.12
            isFlipped = cos(rotation) < 0
        }
        // Subtle draw-time tilt for a bit of extra body wiggle
        bodyWobble = sin(swimPhase) * 0.12
    }

    // MARK: - Jellyfish: vertical pulsing drift
    private func updateJellyfish(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, gravityX: Double) {
        swimPhase += 0.016  // ~6.5s period — slow, languid bob

        // Asymmetric pulse: stronger upward thrust, slow passive sink
        let pulse = sin(swimPhase)
        let pulseForce: CGFloat = pulse > 0 ? CGFloat(pulse * 2.0) : CGFloat(pulse * 0.6)
        velocity.y -= pulseForce  // negative Y = upward in canvas coords

        // Very gentle horizontal drift with gravity, quickly damped
        velocity.x += CGFloat(gravityX * 0.04)
        velocity.x *= 0.96

        // Light vertical damping — less than before so amplitude is larger
        velocity.y *= 0.96

        // Prefer upper-middle water column
        let surfaceY = bounds.height - waterLevelFromBottom(bounds.midX)
        let preferredY = surfaceY + (bounds.height - surfaceY) * 0.35
        let restoreForce = (preferredY - position.y) * 0.002
        velocity.y += restoreForce

        clampSpeed()
        position = position + velocity
        applyBounds(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 30, bottomMargin: 60)

        // Jellyfish always face upright — no rotation
        rotation = 0
        isFlipped = false
        bodyWobble = 0
    }

    // MARK: - Crawler: strict crawling along the bottom and sides (glass)
    private func updateCrawler(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, gravityX: Double, foodPosition: CGPoint?) {
        invalidateTargetIfAboveSurface(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 50)
        // Drift down if unattached
        velocity.x += CGFloat(gravityX * 0.08)

        if let food = foodPosition {
            targetPosition = food
        } else if targetPosition == nil || position.distance(to: targetPosition!) < 30 || Double.random(in: 0...1) < 0.005 {
            let margin: CGFloat = 30
            // Pick a point near the bottom or sides
            if CGFloat.random(in: 0...1) < 0.6 {
                // Bottom target
                targetPosition = CGPoint(x: CGFloat.random(in: margin...(bounds.width - margin)), y: bounds.height - margin)
            } else {
                // Side target (can climb up high)
                let sideX = Bool.random() ? margin : bounds.width - margin
                let surfaceY = bounds.height - waterLevelFromBottom(sideX)
                let minSideY = surfaceY + 60
                let maxSideY = bounds.height - margin
                if minSideY < maxSideY {
                    targetPosition = CGPoint(x: sideX, y: CGFloat.random(in: minSideY...maxSideY))
                } else {
                    // Water too shallow — fall back to bottom target
                    targetPosition = CGPoint(x: CGFloat.random(in: margin...(bounds.width - margin)), y: bounds.height - margin)
                }
            }
        }

        var pathTarget = targetPosition!
        let m: CGFloat = 35
        
        let onLeftWall = position.x <= m + 10
        let onRightWall = position.x >= bounds.width - m - 10
        let onBottom = position.y >= bounds.height - m - 10
        
        let targetOnLeft = targetPosition!.x <= m + 10
        let targetOnRight = targetPosition!.x >= bounds.width - m - 10
        let targetOnBottom = targetPosition!.y >= bounds.height - m - 10
        
        // Pathfind strictly along the perimeter
        if onLeftWall && !targetOnLeft && !onBottom {
            pathTarget = CGPoint(x: m, y: bounds.height - m)
        } else if onRightWall && !targetOnRight && !onBottom {
            pathTarget = CGPoint(x: bounds.width - m, y: bounds.height - m)
        } else if onBottom && targetOnLeft && position.x > m + 10 {
            pathTarget = CGPoint(x: m, y: bounds.height - m)
        } else if onBottom && targetOnRight && position.x < bounds.width - m - 10 {
            pathTarget = CGPoint(x: bounds.width - m, y: bounds.height - m)
        }
        
        // If they fall off or spawn in the middle of the tank, pull them down heavily until they attach
        if !onLeftWall && !onRightWall && !onBottom {
            velocity.y += 0.2
        }

        steerToward(target: pathTarget)

        clampSpeed()
        position = position + velocity
        applyBounds(bounds: bounds, waterLevelFromBottom: waterLevelFromBottom, surfaceMargin: 50, bottomMargin: 20)

        let speed = velocity.length
        if speed > 0.05 {
            // Smooth rotation for crawlers so they don't snap when hitting walls
            let targetRotation = atan2(velocity.y, velocity.x)
            let diff = shortestAngleDiff(from: rotation, to: Double(targetRotation))
            rotation += diff * 0.15
            isFlipped = cos(rotation) < 0
        }
    }

    // MARK: - Shared helpers

    /// Clears targetPosition if it is now above the water surface (e.g. water level dropped),
    /// so the fish immediately picks a new reachable target instead of freezing at the surface.
    private func invalidateTargetIfAboveSurface(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, surfaceMargin: CGFloat) {
        guard let target = targetPosition else { return }
        let tSurfaceY = bounds.height - waterLevelFromBottom(target.x)
        if target.y < tSurfaceY + surfaceMargin {
            targetPosition = nil
        }
    }

    private func steerToward(target: CGPoint?) {
        guard let target = target else { return }
        let desired = target - position
        let dLength = desired.length
        guard dLength > 0 else { return }
        let vDesired = (desired / dLength) * maxSpeed
        let steer = vDesired - velocity
        let steerLength = steer.length
        guard steerLength > 0 else { return }
        velocity = velocity + (steer / steerLength) * min(steerLength, maxForce)
    }

    private func clampSpeed() {
        let speed = velocity.length
        if speed > maxSpeed { velocity = (velocity / speed) * maxSpeed }
    }

    private func applyBounds(bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat, surfaceMargin: CGFloat, bottomMargin: CGFloat) {
        let surfaceY = bounds.height - waterLevelFromBottom(position.x)
        if position.x < 20 { position.x = 20; velocity.x *= -0.5 }
        if position.x > bounds.width - 20 { position.x = bounds.width - 20; velocity.x *= -0.5 }
        if position.y < surfaceY + surfaceMargin { position.y = surfaceY + surfaceMargin; velocity.y *= -0.5 }
        if position.y > bounds.height - bottomMargin { position.y = bounds.height - bottomMargin; velocity.y *= -0.5 }
    }

    /// Returns the shortest signed angle difference in [-π, π] from `from` to `to`.
    private func shortestAngleDiff(from: Double, to: Double) -> Double {
        var diff = to - from
        while diff >  .pi { diff -= 2 * .pi }
        while diff < -.pi { diff += 2 * .pi }
        return diff
    }
    
    func scare(awayFrom point: CGPoint, bounds: CGRect, waterLevelFromBottom: (CGFloat) -> CGFloat) {
        if isDead { return }
        
        var awayVector = position - point
        
        if awayVector.length < 1 {
            awayVector = CGPoint(x: CGFloat.random(in: -1...1), y: CGFloat.random(in: -1...1))
        }
        
        let normalizedDir = awayVector / awayVector.length
        
        // Instant speed burst
        velocity = normalizedDir * (maxSpeed * 4.0)
        
        // Pick a target 250 points away in that direction
        var newTarget = position + (normalizedDir * 250.0)
        
        // Safely clamp the final target to the tank bounds
        if newTarget.x < 40 { newTarget.x = 40 }
        if newTarget.x > bounds.width - 40 { newTarget.x = bounds.width - 40 }
        
        let surfaceY = bounds.height - waterLevelFromBottom(newTarget.x)
        if newTarget.y < surfaceY + 60 { newTarget.y = surfaceY + 60 }
        if newTarget.y > bounds.height - 40 { newTarget.y = bounds.height - 40 }
        
        targetPosition = newTarget
    }
}

// MARK: - CGPoint Math Extensions
extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        return hypot(self.x - other.x, self.y - other.y)
    }
    var length: CGFloat {
        return hypot(x, y)
    }
    static func -(lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        return CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }
    static func +(lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        return CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }
    static func /(lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        return CGPoint(x: lhs.x / rhs, y: lhs.y / rhs)
    }
    static func *(lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        return CGPoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }
}
