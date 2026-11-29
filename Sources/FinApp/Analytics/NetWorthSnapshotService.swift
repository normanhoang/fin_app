import Foundation
import SwiftData

/// Upserts today's net-worth snapshot so the net-worth graph builds history over
/// time. One row per calendar day; re-syncing the same day overwrites it.
enum NetWorthSnapshotService {
    @MainActor
    static func record(value: Decimal, on date: Date = Date(), in context: ModelContext, calendar: Calendar = .current) {
        try? stage(value: value, on: date, in: context, calendar: calendar)
        try? context.save()
    }

    @MainActor
    static func stage(
        value: Decimal, on date: Date = Date(), in context: ModelContext,
        calendar: Calendar = .current
    ) throws {
        let day = calendar.startOfDay(for: date)
        let existing = try context.fetch(FetchDescriptor<NetWorthSnapshot>())
        if let match = existing.first(where: { calendar.isDate($0.day, inSameDayAs: day) }) {
            match.value = value
        } else {
            context.insert(NetWorthSnapshot(day: day, value: value))
        }
    }

    /// After `account.excludeFromNetWorth` flips, rewrites past totals so the
    /// history reads as if the current setting always applied: each day the
    /// account has a balance row, that balance is removed from (or added back to)
    /// the day's total. Days without a row are left as recorded. Today is
    /// restaged from live balances. Applied as a delta rather than a re-sum so
    /// totals that include deleted accounts or predate balance rows survive.
    /// Does not save.
    @MainActor
    static func stageInclusionChange(
        for account: Account, now: Date = Date(), in context: ModelContext,
        calendar: Calendar = .current
    ) throws {
        let id = account.id
        let rows = try context.fetch(FetchDescriptor<AccountBalanceSnapshot>(
            predicate: #Predicate { $0.accountId == id }))
        let totals = try context.fetch(FetchDescriptor<NetWorthSnapshot>())
        for row in rows {
            guard let total = totals.first(where: { calendar.isDate($0.day, inSameDayAs: row.day) })
            else { continue }
            total.value += account.excludeFromNetWorth ? -row.balance : row.balance
        }
        let accounts = try context.fetch(FetchDescriptor<Account>())
        try stage(value: Analytics.netWorth(accounts), on: now, in: context, calendar: calendar)
    }
}
