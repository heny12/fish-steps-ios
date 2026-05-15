import WidgetKit
import SwiftUI

// MARK: - Shared data keys (written by main app via App Group UserDefaults)

private let appGroupID = "group.com.henrychipman.Fish-Steps"
private var sharedDefaults: UserDefaults? { UserDefaults(suiteName: appGroupID) }

// MARK: - Timeline Entry

struct FishWidgetEntry: TimelineEntry {
    let date: Date
    let fillPercentage: Double
    let todaySteps: Double
    let stepGoal: Double
    let streak: Int
    let isDead: Bool

    static let placeholder = FishWidgetEntry(
        date: Date(), fillPercentage: 0.72,
        todaySteps: 7200, stepGoal: 10000, streak: 5, isDead: false
    )
}

// MARK: - Provider

struct FishWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> FishWidgetEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (FishWidgetEntry) -> Void) {
        completion(context.isPreview ? .placeholder : currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FishWidgetEntry>) -> Void) {
        let entry = currentEntry()
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date())!
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func currentEntry() -> FishWidgetEntry {
        let d = sharedDefaults
        return FishWidgetEntry(
            date: Date(),
            fillPercentage: d?.double(forKey: "widget_fillPercentage") ?? 0,
            todaySteps:     d?.double(forKey: "widget_todaySteps")     ?? 0,
            stepGoal:       d?.double(forKey: "widget_stepGoal")       ?? 10000,
            streak:         d?.integer(forKey: "widget_streak")        ?? 0,
            isDead:         d?.bool(forKey: "widget_isDead")           ?? false
        )
    }
}

// MARK: - Animated Water Canvas
//
// Replicates the main app's two-layer sine-wave water system.
// TimelineView(.animation) drives the wave continuously while the widget is on screen.

struct WaterCanvas: View {
    let fill: Double     // 0.0 – 1.0
    let isDead: Bool
    let entryDate: Date  // used for time-of-day lighting (doesn't need to update at 60fps)

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                render(ctx: ctx, size: size, animTime: t)
            }
        }
    }

    // MARK: Render

    private func render(ctx: GraphicsContext, size: CGSize, animTime: Double) {
        // --- 1. Background (above water / dead tank) ---
        let bgColor: Color = isDead
            ? Color(red: 0.06, green: 0.04, blue: 0.03)
            : Color(red: 0.04, green: 0.10, blue: 0.25)
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(bgColor))

        guard fill > 0.001 else { return }

        let clampedFill = min(fill, 1.0)

        // Reserve ~12% at the top so wave crests are always visible, even at 100%
        let displayFill = clampedFill * 0.88

        // Algae builds up as the tank drains (same formula as main app)
        let algaeMix = clampedFill < 0.75 ? min(1.0, (0.75 - clampedFill) * 1.33) : 0.0

        let (backColor, frontColor): (Color, Color) = isDead
            ? (Color(red: 0.18, green: 0.10, blue: 0.04),
               Color(red: 0.22, green: 0.13, blue: 0.05))
            : waterColors(algaeMix: algaeMix)

        // --- 2. Back wave layer (more transparent, slower) ---
        ctx.fill(
            wavePath(size: size, fill: displayFill, t: animTime, phase: 0.0),
            with: .color(backColor.opacity(0.50))
        )

        // --- 3. Front wave layer (more opaque, faster, offset phase) ---
        ctx.fill(
            wavePath(size: size, fill: displayFill, t: animTime, phase: .pi * 0.6),
            with: .color(frontColor.opacity(0.72))
        )

        // --- 4. Surface shimmer (bright streak just under the wave crest) ---
        guard !isDead else { return }
        let waterTopY = size.height * CGFloat(1.0 - displayFill)
        let shimmerH  = size.height * 0.07
        let shimmer   = Gradient(colors: [Color.white.opacity(0.13), .clear])
        ctx.fill(
            Path(CGRect(x: 0, y: waterTopY, width: size.width, height: shimmerH)),
            with: .linearGradient(shimmer,
                startPoint: CGPoint(x: 0, y: waterTopY),
                endPoint:   CGPoint(x: 0, y: waterTopY + shimmerH))
        )
    }

    // MARK: Wave path

    private func wavePath(size: CGSize, fill: Double, t: Double, phase: Double) -> Path {
        var path = Path()
        let waterY = size.height * CGFloat(1.0 - fill)
        let amp: CGFloat = 6

        // Start at the bottom-left corner and trace up to the wave surface
        path.move(to: CGPoint(x: 0, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: waterY))

        var x: CGFloat = 0
        while x <= size.width + 2 {
            // Two overlapping sine waves — different frequencies and speeds, same approach as app
            let w1 = sin(x / size.width * .pi * 3.0 + CGFloat(t * 1.3  + phase)) * amp
            let w2 = sin(x / size.width * .pi * 5.5 + CGFloat(t * 0.85 + phase * 1.7)) * amp * 0.38
            path.addLine(to: CGPoint(x: x, y: waterY + w1 + w2))
            x += 2
        }

        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }

    // MARK: Colors (mirrors getLighting / multiplyColors from the main app)

    private func waterColors(algaeMix: Double) -> (Color, Color) {
        let cal  = Calendar.current
        let hour = Double(cal.component(.hour,   from: entryDate))
                 + Double(cal.component(.minute, from: entryDate)) / 60.0

        // Same keyframes as AquariumView.getLighting
        let nightBack  = Color(red: 0.03, green: 0.06, blue: 0.22)
        let dayBack    = Color(red: 0.05, green: 0.48, blue: 0.82)
        let nightFront = Color(red: 0.06, green: 0.10, blue: 0.30)
        let dayFront   = Color(red: 0.10, green: 0.42, blue: 0.75)

        let t = dayBlend(hour: hour)
        let back  = algaeTint(lerpColor(nightBack,  dayBack,   t: t), mix: algaeMix)
        let front = algaeTint(lerpColor(nightFront, dayFront,  t: t), mix: algaeMix)
        return (back, front)
    }

    private func dayBlend(hour: Double) -> Double {
        if      hour < 7.0  { return 0.0 }
        else if hour < 7.5  { return (hour - 7.0) / 0.5 }
        else if hour < 20.5 { return 1.0 }
        else if hour < 21.0 { return 1.0 - (hour - 20.5) / 0.5 }
        else                { return 0.0 }
    }

    private func lerpColor(_ c1: Color, _ c2: Color, t: Double) -> Color {
        let u1 = UIColor(c1); let u2 = UIColor(c2)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        u1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        u2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(red:   Double(r1 + (r2 - r1) * CGFloat(t)),
                     green: Double(g1 + (g2 - g1) * CGFloat(t)),
                     blue:  Double(b1 + (b2 - b1) * CGFloat(t)))
    }

    // Same blend as AquariumView.multiplyColors — shifts toward olive-green as algaeMix → 1
    private func algaeTint(_ color: Color, mix: Double) -> Color {
        guard mix > 0 else { return color }
        let u = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        u.getRed(&r, green: &g, blue: &b, alpha: &a)
        let m = CGFloat(mix)
        return Color(red:   Double(r * (1 - m) + 0.25 * m),
                     green: Double(g * (1 - m) + 0.45 * m),
                     blue:  Double(b * (1 - m) + 0.15 * m))
    }
}

// MARK: - Small Widget

struct SmallWidgetView: View {
    let entry: FishWidgetEntry

    private var statusEmoji: String {
        if entry.isDead { return "💀" }
        switch entry.fillPercentage {
        case 0.75...: return "🐟"
        case 0.5...:  return "💧"
        case 0.25...: return "⚠️"
        default:      return "🔴"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(statusEmoji)
                        .font(.system(size: 20))
                    Spacer()
                    Text("\(Int(entry.fillPercentage * 100))%")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                }

                Spacer()

                if entry.isDead {
                    Text("Tank empty")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Open app to restart")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.top, 2)
                } else {
                    let progress = min(entry.todaySteps / max(entry.stepGoal, 1), 1.0)
                    Text(stepsString(entry.todaySteps))
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    Text("of \(stepsString(entry.stepGoal)) steps")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        .padding(.top, 1)
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.white.opacity(0.2))
                                .frame(height: 3)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(progressColor(progress))
                                .frame(width: bar.size.width * CGFloat(progress), height: 3)
                        }
                    }
                    .frame(height: 3)
                    .padding(.top, 6)
                }
            }
            .padding(14)
    }
}

// MARK: - Medium Widget

struct MediumWidgetView: View {
    let entry: FishWidgetEntry

    var body: some View {
        HStack(spacing: 0) {
                // Left: water level readout
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.isDead ? "💀" : "🐟")
                        .font(.system(size: 26))
                    Spacer()
                    Text(entry.isDead ? "Dead" : "\(Int(entry.fillPercentage * 100))%")
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    Text(entry.isDead ? "Tank empty" : "Water Level")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.60))
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 1)
                    .padding(.vertical, 10)

                // Right: step stats
                VStack(alignment: .leading, spacing: 10) {
                    mediumStat(label: "Today",  value: stepsString(entry.todaySteps),
                               color: stepColor(entry.todaySteps, goal: entry.stepGoal))
                    mediumStat(label: "Goal",   value: stepsString(entry.stepGoal))
                    mediumStat(label: "Streak", value: "\(entry.streak)d 🔥")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
            }
            .padding(16)
    }

    private func mediumStat(label: String, value: String, color: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.50))
                .shadow(color: .black.opacity(0.2), radius: 1)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        }
    }

    private func stepColor(_ steps: Double, goal: Double) -> Color {
        let p = steps / max(goal, 1)
        switch p {
        case 1.0...: return Color(red: 0.2, green: 0.85, blue: 0.45)
        case 0.5...: return .cyan
        case 0.25...: return .orange
        default: return .white
        }
    }
}

// MARK: - Entry View

struct FishWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: FishWidgetEntry

    var body: some View {
        Group {
            switch family {
            case .systemMedium: MediumWidgetView(entry: entry)
            default:            SmallWidgetView(entry: entry)
            }
        }
        .widgetURL(URL(string: "fishsteps://open"))
    }
}

// MARK: - Widget Configuration

struct FishStepsWidget: Widget {
    let kind = "FishStepsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FishWidgetProvider()) { entry in
            FishWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    WaterCanvas(
                        fill: entry.fillPercentage,
                        isDead: entry.isDead,
                        entryDate: entry.date
                    )
                }
        }
        .configurationDisplayName("Fish Steps")
        .description("Your aquarium's water level and daily step progress.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Entry Point

@main
struct FishStepsWidgetBundle: WidgetBundle {
    var body: some Widget {
        FishStepsWidget()
    }
}

// MARK: - Shared helpers

private func stepsString(_ steps: Double) -> String {
    if steps >= 10000 { return String(format: "%.1fk", steps / 1000) }
    return "\(Int(steps).formatted())"
}

private func progressColor(_ progress: Double) -> Color {
    switch progress {
    case 1.0...:  return Color(red: 0.2, green: 0.85, blue: 0.45)
    case 0.5...:  return .cyan
    case 0.25...: return .orange
    default:      return .red.opacity(0.8)
    }
}
