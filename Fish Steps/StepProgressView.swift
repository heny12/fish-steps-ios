import SwiftUI
import Charts

struct StepProgressView: View {
    @ObservedObject var healthManager: HealthManager
    @State private var records: [DailyStepRecord] = []
    @State private var isLoading = true
    @State private var selectedRecord: DailyStepRecord? = nil

    private let navy = Color(red: 0.04, green: 0.1, blue: 0.25)

    // Last 14 days shown in chart, oldest → newest (left → right)
    private var chartRecords: [DailyStepRecord] {
        Array(records.prefix(14).reversed())
    }

    // MARK: - Summary stats

    private var goalMetCount: Int { records.filter { $0.progress >= 1.0 }.count }
    private var bestRecord: DailyStepRecord? { records.max(by: { $0.steps < $1.steps }) }
    private var weekAverage: Double {
        let week = records.prefix(7)
        guard !week.isEmpty else { return 0 }
        return week.map(\.steps).reduce(0, +) / Double(week.count)
    }

    var body: some View {
        ZStack {
            navy.ignoresSafeArea()

            Group {
                if isLoading {
                    loadingView
                } else if records.isEmpty {
                    emptyView
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 16) {
                            statsRow
                            chartCard
                            historyList
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .navigationTitle("Step History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(navy, for: .navigationBar)
        .onAppear { loadHistory() }
    }

    // MARK: - Loading / Empty

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(.white)
            Text("Loading history...")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 52))
                .foregroundColor(.white.opacity(0.3))
            Text("No history yet")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
            Text("Start walking to see your daily step history here.")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.45))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Stats Row

    private var statsRow: some View {
        HStack(spacing: 10) {
            statPill(
                icon: "flame.fill",
                iconColor: .orange,
                label: "Streak",
                value: "\(healthManager.currentStreak)d"
            )
            statPill(
                icon: "checkmark.circle.fill",
                iconColor: .green,
                label: "Goals Met",
                value: "\(goalMetCount)"
            )
            statPill(
                icon: "arrow.up.circle.fill",
                iconColor: .cyan,
                label: "7-Day Avg",
                value: weekAverage >= 1000
                    ? String(format: "%.1fk", weekAverage / 1000)
                    : "\(Int(weekAverage))"
            )
        }
    }

    private func statPill(icon: String, iconColor: Color, label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .foregroundColor(iconColor)
                .font(.system(size: 18))
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.07))
        )
    }

    // MARK: - Chart Card

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Last \(chartRecords.count) Days")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.5))
                .padding(.horizontal, 4)

            stepChart
                .frame(height: 180)

            if let sel = selectedRecord {
                selectedCallout(sel)
                    .transition(.opacity.combined(with: .scale(0.95, anchor: .top)))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.07))
        )
        .animation(.easeInOut(duration: 0.15), value: selectedRecord?.id)
    }

    private var stepChart: some View {
        Chart {
            chartContent
        }
        .chartXAxis { chartXAxis }
        .chartYAxis { chartYAxis }
        .chartOverlay { proxy in
            GeometryReader { geo in
                chartGestureOverlay(proxy: proxy, geo: geo)
            }
        }
    }

    @ChartContentBuilder
    private var chartContent: some ChartContent {
        if let goal = chartRecords.last?.goal {
            RuleMark(y: .value("Goal", goal))
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .foregroundStyle(Color.white.opacity(0.35))
                .annotation(position: .trailing, alignment: .center) {
                    Text("Goal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.4))
                }
        }
        ForEach(chartRecords) { record in
            BarMark(
                x: .value("Day", record.date, unit: .day),
                y: .value("Steps", record.steps)
            )
            .foregroundStyle(barColor(for: record))
            .cornerRadius(4)
        }
        if let sel = selectedRecord {
            RuleMark(x: .value("Selected", sel.date, unit: .day))
                .foregroundStyle(Color.white.opacity(0.2))
                .lineStyle(StrokeStyle(lineWidth: 28))
        }
    }

    private var chartXAxis: some AxisContent {
        AxisMarks(values: .stride(by: .day)) { value in
            if let date = value.as(Date.self) {
                AxisValueLabel {
                    Text(shortDayLabel(date))
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
        }
    }

    private var chartYAxis: some AxisContent {
        AxisMarks(position: .leading) { value in
            AxisGridLine()
                .foregroundStyle(Color.white.opacity(0.08))
            if let steps = value.as(Double.self) {
                AxisValueLabel {
                    Text(steps >= 1000
                         ? String(format: "%.0fk", steps / 1000)
                         : "\(Int(steps))")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.4))
                }
            }
        }
    }

    @ViewBuilder
    private func chartGestureOverlay(proxy: ChartProxy, geo: GeometryProxy) -> some View {
        Rectangle()
            .fill(Color.clear)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard let plotFrame = proxy.plotFrame else { return }
                        let origin = geo[plotFrame].origin
                        let location = CGPoint(
                            x: drag.location.x - origin.x,
                            y: drag.location.y - origin.y
                        )
                        guard let date: Date = proxy.value(atX: location.x, as: Date.self) else { return }
                        let cal = Calendar.current
                        selectedRecord = chartRecords.min(by: {
                            let d0 = abs(cal.startOfDay(for: $0.date).timeIntervalSince(cal.startOfDay(for: date)))
                            let d1 = abs(cal.startOfDay(for: $1.date).timeIntervalSince(cal.startOfDay(for: date)))
                            return d0 < d1
                        })
                    }
                    .onEnded { _ in
                        withAnimation(.easeOut(duration: 0.25)) { selectedRecord = nil }
                    }
            )
    }

    private func selectedCallout(_ record: DailyStepRecord) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(calloutDateLabel(record.date))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.6))
                Text("\(Int(record.steps).formatted()) steps")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            }
            Spacer()
            if record.progress >= 1.0 {
                Label("Goal met", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.green)
            } else {
                let remaining = Int(record.goal - record.steps)
                Text("\(remaining.formatted()) left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.1))
        )
    }

    // MARK: - History List

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("All Days")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.5))
                .padding(.horizontal, 4)

            LazyVStack(spacing: 8) {
                ForEach(records) { record in
                    DailyStepRow(record: record)
                }
            }
        }
    }

    // MARK: - Helpers

    private func barColor(for record: DailyStepRecord) -> Color {
        if record.isToday { return .cyan }
        switch record.progress {
        case 1.0...:  return Color(red: 0.2, green: 0.85, blue: 0.45)
        case 0.5...:  return Color.cyan.opacity(0.7)
        case 0.25...: return .orange
        default:      return Color.red.opacity(0.75)
        }
    }

    private func shortDayLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "T" }
        let fmt = DateFormatter()
        fmt.dateFormat = "d"
        return fmt.string(from: date)
    }

    private func calloutDateLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE, MMM d"
        return fmt.string(from: date)
    }

    private func loadHistory() {
        isLoading = true
        healthManager.fetchDailyStepHistory { fetched in
            records = fetched
            isLoading = false
        }
    }
}

// MARK: - Daily Step Row

struct DailyStepRow: View {
    let record: DailyStepRecord

    private var dateLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(record.date) { return "Today" }
        if cal.isDateInYesterday(record.date) { return "Yesterday" }
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE, MMM d"
        return fmt.string(from: record.date)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(dateLabel)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                        if record.isToday {
                            Text("Today")
                                .font(.caption2)
                                .fontWeight(.bold)
                                .foregroundColor(.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.cyan)
                                .clipShape(Capsule())
                        }
                    }
                    Text("Goal: \(Int(record.goal).formatted())")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.4))
                }

                Spacer()

                HStack(spacing: 6) {
                    Text(Int(record.steps).formatted())
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(record.progress >= 1.0 ? .green : .white)
                    if record.progress >= 1.0 {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 13))
                    }
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 4)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(progressColor(record.progress))
                        .frame(width: geo.size.width * CGFloat(min(record.progress, 1.0)), height: 4)
                        .animation(.easeOut(duration: 0.5), value: record.progress)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(record.isToday ? Color.cyan.opacity(0.1) : Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(record.isToday ? Color.cyan.opacity(0.3) : Color.clear, lineWidth: 1)
        )
    }

    private func progressColor(_ progress: Double) -> Color {
        switch progress {
        case 1.0...:  return Color(red: 0.2, green: 0.85, blue: 0.45)
        case 0.5...:  return Color.cyan.opacity(0.8)
        case 0.25...: return .orange
        default:      return .red.opacity(0.8)
        }
    }
}
