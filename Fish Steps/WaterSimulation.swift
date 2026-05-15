import SwiftUI
import Combine

struct WaterColumn {
    var height: Double
    var targetHeight: Double
    var velocity: Double
}

struct SplashParticle {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var life: Double
    var maxLife: Double
}

struct AirBubble {
    var x: Double
    var y: Double
    var speed: Double
    var radius: Double
    var phase: Double
    var isForeground: Bool
}

struct FloatingMote {
    var x: Double
    var y: Double          // in water-space (from bottom)
    var vx: Double
    var vy: Double
    var size: Double       // radius in points
    var opacity: Double    // base opacity (0..1)
    var phase: Double      // for gentle wobble
    var phaseSpeed: Double
    var isForeground: Bool
    var life: Double       // seconds remaining
    var maxLife: Double
}

class WaterSimulation {
    var columns: [WaterColumn]
    var particles: [SplashParticle] = []
    var bubbles: [AirBubble] = []
    var motes: [FloatingMote] = []
    
    let k = 0.02
    let dampening = 0.02
    let spread = 0.35
    
    private var isInitialized = false
    private var currentBaseHeight: Double = 0
    
    init(count: Int = 60, baseHeight: Double = 300) {
        columns = Array(repeating: WaterColumn(height: baseHeight, targetHeight: baseHeight, velocity: 0), count: count)
        currentBaseHeight = baseHeight
    }
    
    func update(gravityX: Double, gravityY: Double, width: Double, height: Double, fillPercentage: Double, isLeaking: Bool = true, slowFill: Bool = false) {
        let targetBaseHeight = (height * 0.1) + (height * 0.7 * max(0, fillPercentage))
        
        // Prevent massive initial bounce by setting columns to correct baseline exactly on frame 1
        if !isInitialized {
            currentBaseHeight = targetBaseHeight
            for i in 0..<columns.count {
                columns[i].height = currentBaseHeight
                columns[i].targetHeight = currentBaseHeight
                columns[i].velocity = 0
            }
            isInitialized = true
        }
        
        // Smoothly interpolate currentBaseHeight toward targetBaseHeight to prevent jarring vertical jumps/bounces
        let lerpFactor = slowFill ? 0.02 : 0.08
        currentBaseHeight += (targetBaseHeight - currentBaseHeight) * lerpFactor
        
        // Reduce slosh jitter when the phone is initially flat by clamping out tiny gravities
        let smoothedGravityX = abs(gravityX) < 0.05 ? 0 : gravityX
        // Increased multiplier from 0.9 to 1.8 to allow significantly more extreme water tilting
        let sloshFactor = smoothedGravityX * width * 1.8
        
        for i in 0..<columns.count {
            let normalizedX = Double(i) / Double(columns.count - 1)
            let centeredX = normalizedX - 0.5
            
            columns[i].targetHeight = currentBaseHeight + (sloshFactor * centeredX)
            
            let displacement = columns[i].targetHeight - columns[i].height
            columns[i].velocity += displacement * k
            columns[i].height += columns[i].velocity
            columns[i].velocity *= (1.0 - dampening)
        }
        
        var leftDeltas = Array(repeating: 0.0, count: columns.count)
        var rightDeltas = Array(repeating: 0.0, count: columns.count)
        
        for _ in 0..<4 {
            for i in 0..<columns.count {
                if i > 0 {
                    leftDeltas[i] = spread * (columns[i].height - columns[i - 1].height)
                    columns[i - 1].velocity += leftDeltas[i]
                }
                if i < columns.count - 1 {
                    rightDeltas[i] = spread * (columns[i].height - columns[i + 1].height)
                    columns[i + 1].velocity += rightDeltas[i]
                }
            }
            for i in 0..<columns.count {
                if i > 0 { columns[i - 1].height += leftDeltas[i] }
                if i < columns.count - 1 { columns[i + 1].height += rightDeltas[i] }
            }
        }
        
        // Organic peak splashes: if a column shoots up particularly violently, eject particles!
        for i in 0..<columns.count {
            if columns[i].velocity > 28.0 && Double.random(in: 0...1) > 0.8 {
                let x = (Double(i) / Double(columns.count - 1)) * width
                emitParticles(at: x, y: columns[i].height, count: Int.random(in: 1...3), velocityBoost: columns[i].velocity * 0.2)
            }
        }
        
        // Update particles
        for i in (0..<particles.count).reversed() {
            particles[i].vy -= 0.6 // Gravity pulling down
            particles[i].x += particles[i].vx
            particles[i].y += particles[i].vy
            particles[i].life -= 0.016
            
            if particles[i].life <= 0 {
                particles.remove(at: i)
            }
        }
        
        // Spawn Air Bubbles
        if Double.random(in: 0...1) > 0.98 {
            bubbles.append(AirBubble(
                x: Double.random(in: width * 0.1...width * 0.9),
                y: -20,
                speed: Double.random(in: 1...3),
                radius: Double.random(in: 2...6),
                phase: Double.random(in: 0...Double.pi * 2),
                isForeground: Double.random(in: 0...1) > 0.4
            ))
        }
        
        // Update Air Bubbles
        for i in (0..<bubbles.count).reversed() {
            bubbles[i].y += bubbles[i].speed
            
            // Bubbles are buoyant, so they move opposite to gravity.x
            // If phone tilts left (gravityX < 0), bubbles should go right (+x)
            let buoyantDriftX = -gravityX * bubbles[i].speed * 1.5
            bubbles[i].x += buoyantDriftX
            
            bubbles[i].phase += 0.05
            
            let normalizedX = max(0, min(1, bubbles[i].x / width))
            let index = Int(normalizedX * Double(columns.count - 1))
            let waterLevel = index < columns.count ? columns[index].height : currentBaseHeight
            
            // Pop if it reaches the surface
            if bubbles[i].y >= waterLevel {
                bubbles.remove(at: i)
            }
        }
        
        // Spawn Floating Motes — ambient particulate matter drifting through the water
        let maxMotes = 35
        if motes.count < maxMotes && Double.random(in: 0...1) > 0.92 {
            let moteLife = Double.random(in: 8...20)
            motes.append(FloatingMote(
                x: Double.random(in: width * 0.05...width * 0.95),
                y: Double.random(in: 20...(currentBaseHeight * 0.9)),
                vx: Double.random(in: -0.15...0.15),
                vy: Double.random(in: -0.1...0.1),
                size: Double.random(in: 1.5...4.0),
                opacity: Double.random(in: 0.3...0.7),
                phase: Double.random(in: 0...(Double.pi * 2)),
                phaseSpeed: Double.random(in: 0.01...0.04),
                isForeground: Double.random(in: 0...1) > 0.5,
                life: moteLife,
                maxLife: moteLife
            ))
        }
        
        // Update Floating Motes
        for i in (0..<motes.count).reversed() {
            motes[i].phase += motes[i].phaseSpeed
            
            // Gentle random drift + wobble
            motes[i].vx += Double.random(in: -0.008...0.008)
            motes[i].vy += Double.random(in: -0.006...0.006)
            
            // Respond to device tilt (heavier than bubbles, lighter than water)
            motes[i].vx += gravityX * 0.06
            
            // Damping keeps them slow and floaty
            motes[i].vx *= 0.97
            motes[i].vy *= 0.97
            
            // Wobble on top of linear drift
            let wobbleX = sin(motes[i].phase) * 0.12
            let wobbleY = cos(motes[i].phase * 0.7) * 0.08
            
            motes[i].x += motes[i].vx + wobbleX
            motes[i].y += motes[i].vy + wobbleY
            motes[i].life -= 0.016
            
            // Bounce off walls softly
            if motes[i].x < 10 { motes[i].x = 10; motes[i].vx = abs(motes[i].vx) * 0.5 }
            if motes[i].x > width - 10 { motes[i].x = width - 10; motes[i].vx = -abs(motes[i].vx) * 0.5 }
            
            // Stay within the water column
            let localWaterH = currentBaseHeight
            if motes[i].y < 20 { motes[i].y = 20; motes[i].vy = abs(motes[i].vy) * 0.3 }
            if motes[i].y > localWaterH - 20 { motes[i].y = localWaterH - 20; motes[i].vy = -abs(motes[i].vy) * 0.3 }
            
            // Remove expired motes
            if motes[i].life <= 0 {
                motes.remove(at: i)
            }
        }
        
        // Spawn Leakage Particles (pressure based)
        // High water = more frequent drips/sprays
        let pressureScale = height > 0 ? currentBaseHeight / (height * 0.8) : 0
        if isLeaking && currentBaseHeight > 40 && Double.random(in: 0...1) > (0.98 - (pressureScale * 0.05)) {
            let leakX = 35.0
            let leakY = 105.0
            let vx = Double.random(in: -2...1) // Spray slightly left/out
            let vy = Double.random(in: 1...3) // Initial upward/outward burst
            
            particles.append(SplashParticle(
                x: leakX,
                y: leakY,
                vx: vx,
                vy: vy,
                life: Double.random(in: 0.4...0.7),
                maxLife: 0.7
            ))
        }
    }
    
    func spawnDecorBubble(at x: Double, rate: Double, startY: Double = 35) {
        guard Double.random(in: 0...1) < rate else { return }
        bubbles.append(AirBubble(
            x: x + Double.random(in: -8...8),
            y: startY,
            speed: Double.random(in: 1.5...3.5),
            radius: Double.random(in: 1.5...4.5),
            phase: Double.random(in: 0...Double.pi * 2),
            isForeground: Double.random(in: 0...1) > 0.4
        ))
    }

    func splash(at index: Int, force: Double, x: Double) {
        guard index >= 0 && index < columns.count else { return }
        columns[index].velocity += force
        emitParticles(at: x, y: columns[index].height, count: Int.random(in: 8...15), velocityBoost: force * 0.5)
    }
    
    private func emitParticles(at x: Double, y: Double, count: Int, velocityBoost: Double) {
        for _ in 0..<count {
            let vx = Double.random(in: -4...4)
            let vy = Double.random(in: 4...12) + velocityBoost
            particles.append(SplashParticle(
                x: x, 
                y: y, 
                vx: vx, 
                vy: vy, 
                life: Double.random(in: 0.3...0.8),
                maxLife: 0.8
            ))
        }
    }
}
