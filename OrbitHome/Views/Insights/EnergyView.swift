import Charts
import Foundation
import SwiftUI

struct EnergyDashboardView: View {
    let store: HomeStore
    @State private var sevenDaySamples: [EnergyDaySample] = []
    @State private var currentWeekKWh = 0.0
    @State private var previousWeekKWh = 0.0
    @State private var historyIsAvailable = false
    @State private var isLoadingHistory = false
    @State private var snapshotRevision = 0
    @State private var months: [EnergyMonthSummary] = []
    /// nil shows the live current month; otherwise a past month's totals.
    @State private var selectedMonth: Date?
    @State private var isLoadingMonths = false
    @State private var monthsError: String?

    private var selectedSummary: EnergyMonthSummary? {
        guard let selectedMonth else { return nil }
        return months.first { $0.month == selectedMonth }
    }

    private var energyDevices: [EnergyDeviceDefinition] {
        EnergyDeviceDefinition.all.filter { $0.supportsEnergyEstimate || $0.energyPrefix != nil }
    }

    private var estimatedMonthKWh: Double {
        energyDevices.compactMap { store.estimatedEnergyKWh(for: $0, period: .thisMonth) }.reduce(0, +)
    }

    private var estimatedMonthCost: Double {
        estimatedMonthKWh * store.energySettings.electricityPricePerKWh
    }

    private var weekComparisonText: String {
        guard previousWeekKWh > 0 else { return "Not enough data" }
        let percent = ((currentWeekKWh - previousWeekKWh) / previousWeekKWh) * 100
        return "\(percent >= 0 ? "+" : "")\(Int(percent.rounded()))% vs last week"
    }

    private var hasChartData: Bool {
        sevenDaySamples.contains { $0.estimatedKWh >= 0.001 }
    }

    var body: some View {
        let _ = snapshotRevision
        ZStack {
            AmbientBackground()

            ScrollView {
                LazyVStack(spacing: 18) {
                    monthPicker

                    if let selectedSummary {
                        EnergyPastMonthView(
                            summary: selectedSummary,
                            allMonths: months,
                            pricePerKWh: store.energySettings.electricityPricePerKWh,
                            select: { month in selectedMonth = month }
                        )
                    } else {
                        summaryCard
                        sevenDayChart

                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(title: "Devices")
                            ForEach(EnergyDeviceDefinition.all.filter { $0.id != "vacuum" }) { device in
                                EnergyDeviceCard(store: store, device: device)
                            }
                        }
                    }
                }
                .padding(.horizontal, OrbitSpacing.page)
                .padding(.top, 12)
                .padding(.bottom, 80)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await loadHistory()
                await loadMonths()
            }
        }
        .environment(\.novaClassic, true)
        .navigationTitle("Energy")
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadHistory() }
        .task { await loadMonths() }
        .onChange(of: store.connectionPhase) { _, phase in
            // Monthly statistics come over the WebSocket; retry once it's up.
            if phase == .connected, months.isEmpty { Task { await loadMonths() } }
        }
        .onAppear { snapshotRevision &+= 1 }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("This month")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(estimatedMonthCost, format: .currency(code: "EUR"))
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text("Estimated electricity cost · \(formatEnergy(estimatedMonthKWh))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "bolt.fill")
                    .font(.title2)
                    .foregroundStyle(Color.orbitGold)
                    .frame(width: 50, height: 50)
                    .background(Color.orbitGold.opacity(0.14), in: Circle())
            }

            HStack(spacing: 10) {
                EnergyMetricChip(title: "This week", value: formatEnergy(currentWeekKWh), symbol: "calendar", tint: .orbitIndigo)
                EnergyMetricChip(title: "Trend", value: weekComparisonText, symbol: "chart.line.uptrend.xyaxis", tint: currentWeekKWh <= previousWeekKWh || previousWeekKWh == 0 ? .orbitTeal : .orbitGold)
            }

        }
        .padding(20)
        .orbitGlass(cornerRadius: 30, tint: .orbitGold)
    }

    @ViewBuilder
    private var sevenDayChart: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Daily usage")
                        .font(.headline)
                    Text("Last 7 days")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isLoadingHistory { ProgressView() }
            }

            if hasChartData {
                Chart(sevenDaySamples) { sample in
                    BarMark(
                        x: .value("Day", sample.date, unit: .day),
                        y: .value("kWh", sample.estimatedKWh)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.orbitIndigo, .orbitTeal],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .cornerRadius(5)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { value in
                        AxisValueLabel(format: .dateTime.weekday(.narrow))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(number.formatted(.number.precision(.fractionLength(1))))
                            }
                        }
                    }
                }
                .frame(height: 180)
            } else {
                HStack(spacing: 12) {
                    Image(systemName: historyIsAvailable ? "chart.bar.fill" : "arrow.clockwise")
                        .foregroundStyle(Color.orbitIndigo)
                        .frame(width: 38, height: 38)
                        .background(Color.orbitIndigo.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(historyIsAvailable ? "Your chart is getting ready" : "History is unavailable")
                            .font(.subheadline.weight(.semibold))
                        Text(historyIsAvailable ? "Daily usage will appear as readings accumulate." : "Pull down to try again.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
            }
        }
        .padding(18)
        .orbitGlass(cornerRadius: 28, tint: .orbitIndigo)
    }

    private var monthPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                monthChip(title: "This month", month: nil)
                ForEach(months) { summary in
                    monthChip(title: monthLabel(summary.month), month: summary.month)
                }
                if isLoadingMonths && months.isEmpty {
                    ProgressView().padding(.horizontal, 10)
                } else if let monthsError, months.isEmpty {
                    Button {
                        Task { await loadMonths() }
                    } label: {
                        Label(monthsError, systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func monthChip(title: String, month: Date?) -> some View {
        let isSelected = selectedMonth == month
        return Button {
            OrbitHaptics.selection()
            withAnimation(.snappy(duration: 0.25)) { selectedMonth = month }
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? Color.black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(isSelected ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
        }
        .buttonStyle(OrbitPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func monthLabel(_ month: Date) -> String {
        let sameYear = Calendar.current.isDate(month, equalTo: Date(), toGranularity: .year)
        return month.formatted(sameYear ? .dateTime.month(.wide) : .dateTime.month(.abbreviated).year())
    }

    private func loadMonths() async {
        guard !isLoadingMonths else { return }
        isLoadingMonths = true
        defer { isLoadingMonths = false }
        do {
            let loaded = try await store.fetchMonthlyEnergy()
            months = loaded.filter(\.hasData)
            monthsError = months.isEmpty ? "No past months recorded yet" : nil
        } catch {
            monthsError = "Past months unavailable · tap to retry"
        }
    }

    private func loadHistory() async {
        guard !isLoadingHistory else { return }
        isLoadingHistory = true
        defer { isLoadingHistory = false }
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -14, to: end) ?? end
        guard let history = try? await store.fetchHistory(
            entityIDs: EnergyDeviceDefinition.all.flatMap { device in
                [device.activeEntityID, device.energyTotalEntity].compactMap { $0 }
            },
            start: start,
            end: end
        ) else { return }

        let settings = store.energySettings
        let summary = await Task.detached(priority: .userInitiated) {
            EnergyHistorySummary.make(
                history: history,
                devices: EnergyDeviceDefinition.all.filter { $0.supportsEnergyEstimate || $0.energyPrefix != nil },
                settings: settings,
                now: end
            )
        }.value

        sevenDaySamples = summary.sevenDaySamples
        currentWeekKWh = summary.currentWeekKWh
        previousWeekKWh = summary.previousWeekKWh
        historyIsAvailable = !history.isEmpty
    }

    private func formatRuntime(_ hours: Double?) -> String {
        guard let hours else { return "—" }
        if hours < 1 { return "\(Int((hours * 60).rounded()))m" }
        return String(format: "%.1fh", hours)
    }

    private func formatEnergy(_ kWh: Double) -> String {
        let digits = kWh < 1 ? 3 : 1
        return "\(kWh.formatted(.number.precision(.fractionLength(digits)))) kWh"
    }
}

private struct EnergyHistorySummary: Sendable {
    let sevenDaySamples: [EnergyDaySample]
    let currentWeekKWh: Double
    let previousWeekKWh: Double

    static func make(
        history: [String: [HAHistoryState]],
        devices: [EnergyDeviceDefinition],
        settings: EnergySettings,
        now: Date
    ) -> EnergyHistorySummary {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let parsedHistory = Dictionary(uniqueKeysWithValues: devices.map { device in
            let points = (history[device.activeEntityID] ?? []).compactMap { point -> HistoryPoint? in
                guard let date = OrbitDateParser.date(
                    from: point.lastChanged ?? point.lastUpdated
                ) else { return nil }
                return HistoryPoint(date: date, state: point.state)
            }.sorted { $0.date < $1.date }
            return (device.activeEntityID, points)
        })
        let energyHistory = Dictionary(uniqueKeysWithValues: devices.compactMap { device -> (String, [HistoryPoint])? in
            guard let totalEntity = device.energyTotalEntity else { return nil }
            let points = (history[totalEntity] ?? []).compactMap { point -> HistoryPoint? in
                guard let date = OrbitDateParser.date(from: point.lastChanged ?? point.lastUpdated) else { return nil }
                return HistoryPoint(date: date, state: point.state)
            }.sorted { $0.date < $1.date }
            return (device.id, points)
        })
        let samples = (0..<7).reversed().compactMap { offset -> EnergyDaySample? in
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else {
                return nil
            }

            var kWh = 0.0
            var hours = 0.0
            for device in devices {
                let active = activeHours(
                    points: parsedHistory[device.activeEntityID] ?? [],
                    start: start,
                    end: min(end, now)
                )
                hours += active
                if let recorded = energyDelta(
                    points: energyHistory[device.id] ?? [],
                    start: start,
                    end: min(end, now)
                ) {
                    kWh += recorded
                } else if device.energyTotalEntity == nil, let watts = settings.wattage(for: device.id) {
                    kWh += active * watts / 1_000
                }
            }
            return EnergyDaySample(date: start, runtimeHours: hours, estimatedKWh: kWh)
        }

        guard let currentWeek = calendar.dateInterval(of: .weekOfYear, for: now) else {
            return EnergyHistorySummary(
                sevenDaySamples: samples,
                currentWeekKWh: 0,
                previousWeekKWh: 0
            )
        }
        let previousWeekStart = calendar.date(
            byAdding: .weekOfYear,
            value: -1,
            to: currentWeek.start
        ) ?? currentWeek.start

        func energy(from start: Date, to end: Date) -> Double {
            devices.compactMap { device -> Double? in
                if let recorded = energyDelta(
                    points: energyHistory[device.id] ?? [],
                    start: start,
                    end: end
                ) {
                    return recorded
                }
                guard device.energyTotalEntity == nil,
                      let watts = settings.wattage(for: device.id) else { return 0 }
                let hours = activeHours(
                    points: parsedHistory[device.activeEntityID] ?? [],
                    start: start,
                    end: end
                )
                return hours * watts / 1_000
            }.reduce(0, +)
        }

        return EnergyHistorySummary(
            sevenDaySamples: samples,
            currentWeekKWh: energy(from: currentWeek.start, to: now),
            previousWeekKWh: energy(from: previousWeekStart, to: currentWeek.start)
        )
    }

    private struct HistoryPoint: Sendable {
        let date: Date
        let state: String
    }

    private static func activeHours(points: [HistoryPoint], start: Date, end: Date) -> Double {
        guard end > start else { return 0 }
        var currentState = points.last(where: { $0.date <= start })?.state
            ?? points.first?.state
            ?? "off"
        var cursor = start
        var activeSeconds: TimeInterval = 0

        for point in points where point.date > start && point.date < end {
            if currentState == "on" {
                activeSeconds += point.date.timeIntervalSince(cursor)
            }
            cursor = point.date
            currentState = point.state
        }
        if currentState == "on" {
            activeSeconds += end.timeIntervalSince(cursor)
        }
        return max(activeSeconds / 3_600, 0)
    }

    private static func energyDelta(points: [HistoryPoint], start: Date, end: Date) -> Double? {
        guard end > start, !points.isEmpty else { return nil }

        func value(at date: Date) -> Double? {
            let point = points.last(where: { $0.date <= date }) ?? points.first
            return point.flatMap { Double($0.state) }
        }

        guard let opening = value(at: start), let closing = value(at: end) else { return nil }
        return max(closing - opening, 0)
    }
}

private struct EnergyMetricChip: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct EnergyDeviceCard: View {
    let store: HomeStore
    let device: EnergyDeviceDefinition

    private var currentWatts: Double? { store.currentPowerWatts(for: device) }
    private var todayKWh: Double? { store.estimatedEnergyKWh(for: device, period: .today) }
    private var monthKWh: Double? { store.estimatedEnergyKWh(for: device, period: .thisMonth) }
    private var monthCost: Double? {
        monthKWh.map { $0 * store.energySettings.electricityPricePerKWh }
    }

    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 13) {
                Image(systemName: device.symbol)
                    .font(.headline)
                    .foregroundStyle(Color.orbitIndigo)
                    .frame(width: 43, height: 43)
                    .background(Color.orbitIndigo.opacity(0.19), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(device.name)
                        .font(.headline)
                    Text(device.room.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(monthCost?.formatted(.currency(code: "EUR")) ?? "Collecting")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(monthCost == nil ? Color.secondary : Color.orbitGold)
                    Text(monthKWh.map(formatEnergy) ?? "Waiting for first reading")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Today")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(todayKWh.map(formatEnergy) ?? "Collecting")
                        .font(.caption.weight(.semibold))
                }
                Divider()
                    .frame(height: 28)
                    .opacity(0.15)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Now")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(currentWatts.map { "\($0.formatted(.number.precision(.fractionLength(0)))) W" } ?? "Unavailable")
                        .font(.caption.weight(.semibold))
                }
                Spacer()
                Text(device.measurementKind.label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(device.measurementKind == .measured ? Color.orbitTeal : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        (device.measurementKind == .measured ? Color.orbitTeal : Color.secondary)
                            .opacity(0.10),
                        in: Capsule()
                    )
            }
        }
        .padding(15)
        .orbitGlass(cornerRadius: 23, tint: device.measurementKind == .measured ? .orbitTeal : .orbitIndigo)
    }

    private func formatEnergy(_ kWh: Double) -> String {
        let digits = kWh < 1 ? 3 : 1
        return "\(kWh.formatted(.number.precision(.fractionLength(digits)))) kWh"
    }
}

// MARK: - Past month

private struct EnergyPastMonthView: View {
    let summary: EnergyMonthSummary
    let allMonths: [EnergyMonthSummary]
    let pricePerKWh: Double
    let select: (Date) -> Void

    private var devices: [(device: EnergyDeviceDefinition, kWh: Double)] {
        EnergyDeviceDefinition.all
            .compactMap { device in summary.deviceKWh[device.id].map { (device, $0) } }
            .sorted { $0.kWh > $1.kWh }
    }

    private var previous: EnergyMonthSummary? {
        allMonths.first { $0.month < summary.month }
    }

    private var comparisonText: String {
        guard let previous, previous.totalKWh > 0 else { return "No earlier month" }
        let percent = ((summary.totalKWh - previous.totalKWh) / previous.totalKWh) * 100
        return "\(percent >= 0 ? "+" : "")\(Int(percent.rounded()))% vs \(previous.month.formatted(.dateTime.month(.abbreviated)))"
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(summary.month.formatted(.dateTime.month(.wide).year()))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(summary.totalKWh * pricePerKWh, format: .currency(code: "EUR"))
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                        Text("Recorded by Home Assistant · \(formatEnergy(summary.totalKWh))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "calendar")
                        .font(.title2)
                        .foregroundStyle(Color.orbitGold)
                        .frame(width: 50, height: 50)
                        .background(Color.orbitGold.opacity(0.14), in: Circle())
                }

                HStack(spacing: 10) {
                    EnergyMetricChip(
                        title: "Top device",
                        value: devices.first.map { $0.device.shortName } ?? "—",
                        symbol: devices.first?.device.symbol ?? "bolt",
                        tint: .orbitIndigo
                    )
                    EnergyMetricChip(
                        title: "Trend",
                        value: comparisonText,
                        symbol: "chart.line.uptrend.xyaxis",
                        tint: (previous.map { summary.totalKWh <= $0.totalKWh } ?? true) ? .orbitTeal : .orbitGold
                    )
                }

                Text("Cost uses today's tariff (\(pricePerKWh.formatted(.currency(code: "EUR").precision(.fractionLength(4))))/kWh). Device rows marked Estimated come from Home Assistant's runtime-based power models, not a meter.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .orbitGlass(cornerRadius: 30, tint: .orbitGold)

            if allMonths.count > 1 {
                monthChart
            }

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "Devices")
                ForEach(devices, id: \.device.id) { entry in
                    deviceRow(entry.device, kWh: entry.kWh)
                }
            }
        }
    }

    private var monthChart: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Monthly usage")
                    .font(.headline)
                Text("Tap a bar to open that month")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Chart(allMonths.reversed()) { month in
                BarMark(
                    x: .value("Month", month.month, unit: .month),
                    y: .value("kWh", month.totalKWh)
                )
                .foregroundStyle(
                    month.month == summary.month
                        ? AnyShapeStyle(Color.orbitGold)
                        : AnyShapeStyle(Color.orbitIndigo.opacity(0.55))
                )
                .cornerRadius(5)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.narrow))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(number.formatted(.number.precision(.fractionLength(0))))
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { location in
                            guard let plotFrame = proxy.plotFrame else { return }
                            let x = location.x - geometry[plotFrame].origin.x
                            guard let date: Date = proxy.value(atX: x),
                                  let month = Calendar.current.dateInterval(of: .month, for: date)?.start,
                                  allMonths.contains(where: { $0.month == month }) else { return }
                            OrbitHaptics.selection()
                            select(month)
                        }
                }
            }
            .frame(height: 170)
        }
        .padding(18)
        .orbitGlass(cornerRadius: 28, tint: .orbitIndigo)
    }

    private func deviceRow(_ device: EnergyDeviceDefinition, kWh: Double) -> some View {
        let share = summary.totalKWh > 0 ? kWh / summary.totalKWh : 0
        return VStack(spacing: 10) {
            HStack(spacing: 13) {
                Image(systemName: device.symbol)
                    .font(.headline)
                    .foregroundStyle(Color.orbitIndigo)
                    .frame(width: 43, height: 43)
                    .background(Color.orbitIndigo.opacity(0.19), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(device.name)
                        .font(.headline)
                    Text("\(device.room.name) · \(device.measurementKind.label)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(kWh * pricePerKWh, format: .currency(code: "EUR"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.orbitGold)
                    Text(formatEnergy(kWh))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.06))
                    Capsule().fill(Color.orbitIndigo.gradient)
                        .frame(width: max(geometry.size.width * share, 4))
                }
            }
            .frame(height: 5)
            .accessibilityLabel("\(Int((share * 100).rounded())) percent of the month")
        }
        .padding(15)
        .orbitGlass(cornerRadius: 23, tint: device.measurementKind == .measured ? .orbitTeal : .orbitIndigo)
    }

    private func formatEnergy(_ kWh: Double) -> String {
        let digits = kWh < 1 ? 3 : 1
        return "\(kWh.formatted(.number.precision(.fractionLength(digits)))) kWh"
    }
}
