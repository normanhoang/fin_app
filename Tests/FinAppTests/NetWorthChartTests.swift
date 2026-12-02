import XCTest
@testable import FinApp

/// The chart's per-render math runs on plain points (not SwiftData rows) so
/// scrubbing stays cheap; these pin its behavior.
final class NetWorthChartTests: XCTestCase {
    private func point(_ day: Int, _ value: Double) -> NWPoint {
        NWPoint(day: Date(timeIntervalSince1970: Double(day) * 86_400), value: value,
                amount: Decimal(value))
    }

    func testYDomainHugsDataWithHeadroom() {
        let d = NetWorthChart.yDomain([point(0, 100), point(1, 200)])
        XCTAssertEqual(d.lowerBound, 92, accuracy: 0.001)   // 100 − 8% of 100
        XCTAssertEqual(d.upperBound, 225, accuracy: 0.001)  // 200 + 25% of 100
    }

    func testYDomainFlatHistoryHasNonZeroSpan() {
        let d = NetWorthChart.yDomain([point(0, 5000), point(1, 5000)])
        XCTAssertLessThan(d.lowerBound, 5000)
        XCTAssertGreaterThan(d.upperBound, 5000)
    }

    func testNearestPicksClosestDay() {
        let pts = [point(0, 1), point(10, 2), point(20, 3)]
        let probe = Date(timeIntervalSince1970: 12 * 86_400)
        XCTAssertEqual(NetWorthChart.nearest(to: probe, in: pts)?.value, 2)
    }

    /// 400 points: one render's math must be well under a frame. The old
    /// per-mark recomputation over SwiftData rows took ~250 ms here.
    func testPerRenderMathIsCheap() {
        let pts = (0..<400).map { point($0, Double(100_000 + $0 * 37)) }
        let start = Date()
        _ = NetWorthChart.yDomain(pts)
        _ = NetWorthChart.nearest(to: Date(timeIntervalSince1970: 150 * 86_400), in: pts)
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.008)
    }
}
