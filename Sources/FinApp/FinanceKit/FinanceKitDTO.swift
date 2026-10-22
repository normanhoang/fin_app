import Foundation

/// FinanceKit data mapped to plain values (amounts already signed per app
/// convention), so the importer and tests never touch FinanceKit types.
struct FKTransaction: Equatable, Sendable {
    enum Status: Sendable { case booked, pending, rejected, memo }
    let id: UUID
    let posted: Date
    let amount: Decimal
    let detail: String
    let payee: String?
    let status: Status
}

struct FKAccount: Equatable, Sendable {
    let id: UUID
    let institutionName: String
    let displayName: String
    let currency: String
    let isLiability: Bool
    let balance: Decimal
    let availableBalance: Decimal?
    let balanceDate: Date
    let transactions: [FKTransaction]
}

enum FinanceKitMapping {
    /// Transactions: debit = money out (purchase) → negative; credit → positive.
    static func signed(_ amount: Decimal, isDebit: Bool) -> Decimal {
        isDebit ? -amount.magnitude : amount.magnitude
    }

    /// Balances ignore the indicator: Apple flipped it between iOS versions
    /// (Card owed was `.credit`, now `.debit`; Cash the reverse, same records).
    /// Assets (Cash/Savings) are positive; a liability is owed → negative. An
    /// overpaid card shows negative — rare, and better than a flipped sign.
    static func balance(_ amount: Decimal, isLiability: Bool) -> Decimal {
        isLiability ? -amount.magnitude : amount.magnitude
    }
}
