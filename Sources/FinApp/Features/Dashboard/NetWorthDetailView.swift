import SwiftUI
import SwiftData
import Charts

/// Selectable time window for the net-worth chart.
enum NWRange: String, CaseIterable, Identifiable {
    case oneMonth = "1M", threeMonths = "3M", sixMonths = "6M"
    case ytd = "YTD", oneYear = "1Y", all = "All"
    var id: String { rawValue }

    /// Earliest day to include; nil means no lower bound (All).
    func start(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        switch self {
        case .oneMonth: calendar.date(byAdding: .month, value: -1, to: now)
        case .threeMonths: calendar.date(byAdding: .month, value: -3, to: now)
        case .sixMonths: calendar.date(byAdding: .month, value: -6, to: now)
        case .ytd: calendar.date(from: calendar.dateComponents([.year], from: now))
        case .oneYear: calendar.date(byAdding: .year, value: -1, to: now)
        case .all: nil
        }
    }
}

struct NetWorthDetailView: View {
    @Environment(AppRouter.self) private var router
    @Query(sort: \NetWorthSnapshot.day) private var snapshots: [NetWorthSnapshot]
    @Query(sort: \AccountBalanceSnapshot.day) private var accountSnapshots: [AccountBalanceSnapshot]
    @Query private var accounts: [Account]
    @State private var range: NWRange = .sixMonths

    private var filtered: [NetWorthSnapshot] {
        guard let start = range.start() else { return snapshots }
        return snapshots.filter { $0.day >= start }
    }

    /// Fractional change across the selected range; nil when <2 points or zero baseline.
    private var rangeDelta: Double? {
        guard let first = filtered.first, let last = filtered.last, first.day < last.day else { return nil }
        let from = (first.value as NSDecimalNumber).doubleValue
        guard from != 0 else { return nil }
        let to = (last.value as NSDecimalNumber).doubleValue
        return (to - from) / abs(from)
    }

    var body: some View {
        Group {
            if snapshots.count < 2 {
                ContentUnavailableView(
                    "Building History",
                    systemImage: "chart.line.uptrend.xyaxis",
                    description: Text("Your net worth graph fills in as you sync over the coming days.")
                )
            } else {
                List {
                    Section {
                        // One row for picker + chip + chart so List draws no
                        // separator between them. Even spacing keeps the chip
                        // visually centered between the buttons and the graph.
                        VStack(spacing: 12) {
                            rangePicker
                            if let rangeDelta {
                                HStack { Spacer(); deltaChip(rangeDelta) }
                            }
                            chart
                        }
                    }
                    .listRowBackground(Color.surface)
                    contributionSection
                }
                .screenBackground()
            }
        }
        .navigationTitle("Net Worth")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { router.suppressPageSwipe = false }
    }

    private var rangePicker: some View {
        HStack(spacing: 8) {
            ForEach(NWRange.allCases) { option in
                Button {
                    range = option
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(range == option ? Color.brand : Color.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background((range == option ? Color.brand.opacity(0.16) : Color.surfaceElevated),
                                    in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
    }

    private func deltaChip(_ value: Double) -> some View {
        let up = value >= 0
        return HStack(spacing: 3) {
            Image(systemName: up ? "arrow.up.right" : "arrow.down.right")
            Text(value.formatted(.percent.precision(.fractionLength(1))))
        }
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .foregroundStyle(up ? Color.positive : Color.negative)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background((up ? Color.positive : Color.negative).opacity(0.12), in: Capsule())
    }

    @ViewBuilder
    private var chart: some View {
        if filtered.count < 2 {
            Text("Not enough history for this range yet.")
                .font(.subheadline)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            // Read SwiftData rows into plain values once; the chart subview owns
            // the scrub state so drag frames re-render only the chart.
            NetWorthChart(points: filtered.map {
                NWPoint(day: $0.day, value: ($0.value as NSDecimalNumber).doubleValue, amount: $0.value)
            })
        }
    }

    /// Per-account contribution deltas over the selected range.
    private var contributions: [(account: Account, delta: Decimal)] {
        let end = Date()
        let start = range.start() ?? accountSnapshots.first?.day ?? end
        guard start < end else { return [] }
        return Analytics.accountRangeDeltas(accountSnapshots, accounts: accounts,
                                            in: DateInterval(start: start, end: end))
    }

    @ViewBuilder
    private var contributionSection: some View {
        let rows = contributions
        if !rows.isEmpty {
            Section {
                ForEach(rows, id: \.account.id) { row in
                    HStack {
                        Text(row.account.displayName)
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color.textPrimary)
                        Spacer()
                        Text(signedWhole(row.delta))
                            .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            // Gains earn green; losses stay neutral (red is
                            // reserved for liabilities).
                            .foregroundStyle(row.delta > 0 ? Color.positive : Color.textPrimary)
                    }
                    .listRowBackground(Color.surface)
                }
            } header: {
                Text("Change this range")
            }
        }
    }

    /// "+$1,024" / "−$88" — signed, whole dollars.
    private func signedWhole(_ value: Decimal) -> String {
        let magnitude = abs(value).formatted(.currency(code: "USD").precision(.fractionLength(0)))
        return value < 0 ? "−\(magnitude)" : "+\(magnitude)"
    }
}

/// One plotted day — plain values, so chart rendering never touches SwiftData.
struct NWPoint: Identifiable, Equatable {
    let day: Date
    let value: Double
    /// Exact amount for the scrub label (`value` is for plotting).
    let amount: Decimal
    var id: Date { day }
}

/// Net-worth line chart with scrub-to-inspect. Owns the scrub state so a drag
/// only re-renders this view, and does all per-render work once (not per mark).
struct NetWorthChart: View {
    let points: [NWPoint]

    @Environment(AppRouter.self) private var router
    @State private var selectedDate: Date?
    /// True while a finger is down on the chart, so page swiping is blocked from
    /// touch-down — not just once a scrub selection engages.
    @State private var chartTouch = false

    /// Y range hugging the data (not zero-based) so small changes read as slope.
    /// Top headroom keeps the scrub popup clear of a near-max dot.
    static func yDomain(_ points: [NWPoint]) -> ClosedRange<Double> {
        let maxV = points.map(\.value).max() ?? 1
        let minV = points.map(\.value).min() ?? 0
        // Flat history (or a single value) still needs a non-zero span.
        let span = Swift.max(maxV - minV, Swift.max(abs(maxV) * 0.01, 1))
        return (minV - span * 0.08) ... (maxV + span * 0.25)
    }

    /// Point whose day is closest to `date`.
    static func nearest(to date: Date, in points: [NWPoint]) -> NWPoint? {
        points.min { abs($0.day.timeIntervalSince(date)) < abs($1.day.timeIntervalSince(date)) }
    }

    var body: some View {
        let domain = Self.yDomain(points)
        let selected = selectedDate.flatMap { Self.nearest(to: $0, in: points) }
        Chart {
            ForEach(points) { point in
                LineMark(
                    x: .value("Day", point.day, unit: .day),
                    y: .value("Net Worth", point.value)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.brand)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                // Fill starts at the domain floor, not 0 — with a data-hugging
                // domain a 0 baseline would paint below the plot (no clipping).
                AreaMark(
                    x: .value("Day", point.day, unit: .day),
                    yStart: .value("Base", domain.lowerBound),
                    yEnd: .value("Net Worth", point.value)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(.linearGradient(
                    colors: [.brand.opacity(0.30), .brand.opacity(0.02)],
                    startPoint: .top, endPoint: .bottom
                ))
            }

            if let selected {
                RuleMark(x: .value("Day", selected.day, unit: .day))
                    .foregroundStyle(Color.textSecondary.opacity(0.4))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                // The label rides the PointMark (the last-drawn mark) so it renders
                // on top of every other element; `y: .disabled` keeps it directly
                // above the dot instead of being pushed down onto it.
                PointMark(
                    x: .value("Day", selected.day, unit: .day),
                    y: .value("Net Worth", selected.value)
                )
                .foregroundStyle(Color.brand)
                .symbolSize(80)
                .annotation(position: .top, spacing: 8,
                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                    scrubLabel(selected)
                }
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartYScale(domain: domain)
        .chartXAxis {
            // Cap the number of labels and tilt them so dense data doesn't overlap.
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisGridLine().foregroundStyle(Color.hairline)
                AxisValueLabel(anchor: .topTrailing) {
                    if let day = value.as(Date.self) {
                        Text(day, format: .dateTime.month(.abbreviated).day())
                            .font(.caption2)
                            .fixedSize()
                            // rotationEffect doesn't change the layout box, so
                            // the tilted text pokes ~13pt above and below it and
                            // gets clipped/crosses the axis. Vertical padding
                            // grows the box so the chart reserves enough room.
                            .padding(.vertical, 10)
                            .rotationEffect(.degrees(-35))
                            .foregroundStyle(Color.textSecondary)
                    }
                }
            }
        }
        .chartYAxis { AxisMarks { _ in
            AxisGridLine().foregroundStyle(Color.hairline)
            AxisValueLabel().foregroundStyle(Color.textSecondary)
        } }
        .frame(height: 260)
        .padding(.bottom, 8)
        // Block page swiping from the moment a touch moves on the chart —
        // waiting for chartXSelection to engage lets the pager grab the
        // first ~10pt and slide the page. simultaneousGesture keeps the
        // scrub and vertical List scroll working.
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    // Only write on the transition — not every drag frame.
                    if !chartTouch {
                        chartTouch = true
                        updateSuppress()
                    }
                }
                .onEnded { _ in
                    chartTouch = false
                    updateSuppress()
                }
        )
        .accessibilityIdentifier("netWorthChart")
        // While a finger is on the chart or a scrub selection is active, the
        // horizontal drag is the chart's — block the left-swipe-to-next-tab
        // gesture so scrubbing can't page away.
        .onChange(of: selectedDate) { updateSuppress() }
    }

    private func updateSuppress() {
        router.suppressPageSwipe = chartTouch || selectedDate != nil
    }

    private func scrubLabel(_ point: NWPoint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(point.day, format: .dateTime.month(.abbreviated).day().year())
                .font(.caption2)
                .foregroundStyle(Color.textSecondary)
            Text(Money.string(point.amount))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.textPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.surfaceElevated, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.hairline))
    }
}
