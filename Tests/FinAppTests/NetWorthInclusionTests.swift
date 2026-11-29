import XCTest
import SwiftData
@testable import FinApp

/// Toggling an account in or out of net worth rewrites past totals from that
/// account's daily balance rows, so the history graph doesn't jump.
@MainActor
final class NetWorthInclusionTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func oct(_ d: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 10, day: d))!
    }

    private func byDay(_ ctx: ModelContext) throws -> [Int: Decimal] {
        Dictionary(uniqueKeysWithValues: try ctx.fetch(FetchDescriptor<NetWorthSnapshot>())
            .map { (cal.component(.day, from: $0.day), $0.value) })
    }

    /// "joint" has rows on 10-12…14 (500, 600, 700); "mine" is 1000 every day.
    /// Days 10-11 predate joint's rows; today is 10-16.
    private func seed(_ ctx: ModelContext) -> Account {
        let mine = Account(id: "mine", org: "Bank", name: "Mine", currency: "USD",
                           balance: 1000, balanceDate: oct(16))
        let joint = Account(id: "joint", org: "Bank", name: "Joint", currency: "USD",
                            balance: 800, balanceDate: oct(16))
        ctx.insert(mine); ctx.insert(joint)
        for (d, b) in [12: Decimal(500), 13: 600, 14: 700] {
            ctx.insert(AccountBalanceSnapshot(accountId: "joint", day: oct(d), balance: b))
        }
        for (d, v) in [11: Decimal(1000), 12: 1500, 13: 1600, 14: 1700, 16: 1800] {
            ctx.insert(NetWorthSnapshot(day: oct(d), value: v))
        }
        try? ctx.save()
        return joint
    }

    func testExcludingSubtractsAccountRowsFromHistory() throws {
        let container = AppSchema.makeInMemoryContainer()
        let ctx = container.mainContext
        let joint = seed(ctx)

        joint.excludeFromNetWorth = true
        try NetWorthSnapshotService.stageInclusionChange(for: joint, now: oct(16), in: ctx, calendar: cal)

        XCTAssertEqual(try byDay(ctx), [11: 1000, 12: 1000, 13: 1000, 14: 1000, 16: 1000])
    }

    func testReincludingRestoresHistory() throws {
        let container = AppSchema.makeInMemoryContainer()
        let ctx = container.mainContext
        let joint = seed(ctx)

        joint.excludeFromNetWorth = true
        try NetWorthSnapshotService.stageInclusionChange(for: joint, now: oct(16), in: ctx, calendar: cal)
        joint.excludeFromNetWorth = false
        try NetWorthSnapshotService.stageInclusionChange(for: joint, now: oct(16), in: ctx, calendar: cal)

        XCTAssertEqual(try byDay(ctx), [11: 1000, 12: 1500, 13: 1600, 14: 1700, 16: 1800])
    }

    /// Today's total comes from live balances, even with no row for today yet.
    func testTodayUsesLiveBalances() throws {
        let container = AppSchema.makeInMemoryContainer()
        let ctx = container.mainContext
        let joint = seed(ctx)
        try ctx.delete(model: NetWorthSnapshot.self, where: #Predicate { $0.value == 1800 })

        joint.excludeFromNetWorth = true
        try NetWorthSnapshotService.stageInclusionChange(for: joint, now: oct(16), in: ctx, calendar: cal)

        XCTAssertEqual(try byDay(ctx)[16], 1000)
    }
}
