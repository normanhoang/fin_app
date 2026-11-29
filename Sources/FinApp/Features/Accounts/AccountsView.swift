import SwiftUI
import SwiftData

/// Row order within each type group.
enum AccountSortMode: String, CaseIterable, Identifiable {
    case balance, name, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .balance: "Balance"
        case .name: "Name"
        case .custom: "Custom"
        }
    }
}

struct AccountsView: View {
    @Environment(AppRouter.self) private var router
    @Environment(SyncCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var context
    @Query(sort: \Account.name) private var accounts: [Account]
    @Query private var dismissedDuplicates: [DismissedDuplicate]
    @State private var showingAdd = false
    /// Duplicate pair opened from the banner's Review button.
    @State private var reviewing: DuplicateSuggestion?
    /// Delete confirmed in that sheet, run once it's fully dismissed so it never
    /// re-renders against a deleted account.
    @State private var pendingDuplicateDelete: (flaggedID: String, targetID: String?)?
    @State private var path = NavigationPath()
    /// Bumped on tab arrival to rebuild the List at the very top.
    @State private var topReset = 0
    /// Type groups the user has collapsed; empty = all expanded (default).
    @State private var collapsedTypes: Set<AccountType> = []
    /// Row order within each type group, persisted across launches.
    @AppStorage("accountsSortMode") private var sortModeRaw = AccountSortMode.balance.rawValue

    private var sortMode: AccountSortMode {
        // Custom sort is retired from the menu; treat any persisted value as Balance.
        get {
            let mode = AccountSortMode(rawValue: sortModeRaw) ?? .balance
            return mode == .custom ? .balance : mode
        }
        nonmutating set { sortModeRaw = newValue.rawValue }
    }

    /// Accounts of one type, kept together as a subsection.
    private struct TypeGroup: Identifiable {
        let type: AccountType
        let accounts: [Account]
        var id: String { type.rawValue }
        /// Net-worth-excluded accounts stay listed but don't count toward totals.
        var subtotal: Decimal { Analytics.netWorth(accounts) }
    }

    private func groups(debt: Bool) -> [TypeGroup] {
        Dictionary(grouping: accounts.filter { $0.accountType.isDebt == debt }, by: \.accountType)
            .map { type, accts in
                TypeGroup(type: type, accounts: accts.sorted {
                    switch sortMode {
                    case .balance where $0.balance.magnitude != $1.balance.magnitude:
                        return $0.balance.magnitude > $1.balance.magnitude
                    case .custom where $0.customSortIndex != $1.customSortIndex:
                        return $0.customSortIndex < $1.customSortIndex
                    default:
                        return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
                    }
                })
            }
            .sorted { $0.type.sortIndex < $1.type.sortIndex }
    }

    private var assetGroups: [TypeGroup] { groups(debt: false) }
    private var debtGroups: [TypeGroup] { groups(debt: true) }
    private var allTypes: Set<AccountType> { Set((assetGroups + debtGroups).map(\.type)) }
    /// Superset, not equality: `collapsedTypes` can hold stale types (e.g. after an
    /// account is retyped), which would otherwise make collapse-all a visual no-op.
    private var allCollapsed: Bool { collapsedTypes.isSuperset(of: allTypes) }
    private func total(_ groups: [TypeGroup]) -> Decimal { groups.reduce(Decimal(0)) { $0 + $1.subtotal } }

    var body: some View {
        // Detection runs once per render; rows only look up the flagged set.
        let duplicates = duplicateSuggestions
        let flaggedIDs = Set(duplicates.map(\.flaggedID))
        NavigationStack(path: $path) {
            Group {
                if accounts.isEmpty {
                    ContentUnavailableView {
                        Label("No Accounts", systemImage: "building.columns")
                    } description: {
                        Text("Connect SimpleFin or add a manual account with the + button.")
                    } actions: {
                        Link("SimpleFin Setup Guide",
                             destination: URL(string: "https://normanhoang.github.io/fin_app/simplefin-setup")!)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Color.brand)
                            .accessibilityIdentifier("simplefinSetupLink")
                    }
                } else {
                    List {
                        if !coordinator.supersededStillLinked.isEmpty { unlinkBannerSection }
                        ForEach(duplicates) { duplicateBannerSection($0) }
                        netWorthSection
                        // One Section per type so the inset card rounds at each type's
                        // top and bottom. The Assets/Liabilities eyebrows get their own
                        // header-only Sections so the List's section spacing applies
                        // uniformly — eyebrow-to-type and type-to-type gaps match,
                        // expanded or collapsed.
                        if !assetGroups.isEmpty {
                            eyebrowSection("Assets", total: total(assetGroups))
                            ForEach(assetGroups) { typeSection($0, flagged: flaggedIDs) }
                        }
                        if !debtGroups.isEmpty {
                            eyebrowSection("Liabilities", total: total(debtGroups))
                            ForEach(debtGroups) { typeSection($0, flagged: flaggedIDs) }
                        }
                        syncFooterSection
                    }
                    .listRowSeparatorTint(Color.hairline)
                    .screenBackground()
                    .id(topReset)
                    .animation(.easeInOut(duration: 0.25), value: collapsedTypes)
                }
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle("Accounts")
            .fixLargeTitleInset(trigger: topReset)
            .navigationDestination(for: Account.self) { AccountDetailView(account: $0) }
            .navigationDestination(for: Transaction.self) { TransactionDetailView(transaction: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAdd = true } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.brand)
                            Text("Add")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.textPrimary)
                        }
                    }
                    .accessibilityLabel("Add account")
                    .accessibilityIdentifier("addAccountButton")
                }
                if #available(iOS 26.0, *) {
                    // Split each control into its own glass pill instead of
                    // sharing one capsule.
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort", selection: Binding(
                            get: { sortMode },
                            set: { sortModeRaw = $0.rawValue }
                        )) {
                            ForEach(AccountSortMode.allCases.filter { $0 != .custom }) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        Divider()
                        Button(allCollapsed ? "Expand All" : "Collapse All") {
                            collapsedTypes = allCollapsed ? [] : allTypes
                        }
                        .accessibilityIdentifier("accountCollapseAllToggle")
                    } label: {
                        HStack(spacing: 3) {
                            Text(sortMode.label)
                                .font(.system(size: 13, weight: .medium))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Color.textPrimary)
                    }
                    .accessibilityIdentifier("accountSortMenu")
                }
            }
            .sheet(isPresented: $showingAdd) { AddAccountView() }
            .sheet(item: $reviewing, onDismiss: performPendingDuplicateDelete) { suggestion in
                if let flagged = accounts.first(where: { $0.id == suggestion.flaggedID }) {
                    DuplicateDeleteSheet(
                        account: flagged,
                        candidates: DuplicateDetector.candidates(for: flagged, among: accounts),
                        suggestedID: suggestion.matchID
                    ) { target in
                        pendingDuplicateDelete = (flagged.id, target?.id)
                    }
                }
            }
        }
        .onChange(of: router.selectedTab) {
            if router.selectedTab == AppTab.accounts.rawValue {
                router.subpageOpen = !path.isEmpty
                topReset += 1
            } else { path = NavigationPath() }
        }
        .onChange(of: path) {
            if router.selectedTab == AppTab.accounts.rawValue { router.subpageOpen = !path.isEmpty }
        }
    }

    // MARK: Net-worth summary

    /// Shown while SimpleFin still returns an account that was merged into
    /// FinanceKit. Not dismissable — it clears once the user unlinks in Bridge.
    private var unlinkBannerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(ListFormatter.localizedString(byJoining: coordinator.supersededStillLinked)) now syncs from Apple Wallet. Remove it from SimpleFin Bridge to stop duplicate syncing.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.textPrimary)
                Link("Open Bridge \u{2192}",
                     destination: URL(string: "https://beta-bridge.simplefin.org/auth/login")!)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.brand)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("unlinkBridgeBanner")
        }
    }

    private var duplicateSuggestions: [DuplicateSuggestion] {
        DuplicateDetector.suggestions(accounts: accounts,
                                      dismissed: Set(dismissedDuplicates.map(\.key)), in: context)
    }

    private func performPendingDuplicateDelete() {
        guard let pending = pendingDuplicateDelete else { return }
        pendingDuplicateDelete = nil
        guard let flagged = accounts.first(where: { $0.id == pending.flaggedID }) else { return }
        let target = accounts.first { $0.id == pending.targetID }
        try? AccountMerge.delete(flagged, mergingInto: target, in: context)
    }

    private func name(of id: String) -> String {
        accounts.first { $0.id == id }?.displayName ?? ""
    }

    /// A likely duplicate pair. Review opens the Delete Duplicate Account sheet;
    /// "Not a duplicate" dismisses the pair for good.
    private func duplicateBannerSection(_ suggestion: DuplicateSuggestion) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("Possible duplicate. \u{201C}\(name(of: suggestion.flaggedID))\u{201D} looks like the same account as \u{201C}\(name(of: suggestion.matchID))\u{201D}.")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.textPrimary)
                HStack(spacing: 16) {
                    // Borderless so each button gets its own tap target inside the row.
                    Button("Review") { reviewing = suggestion }
                        .buttonStyle(.borderless)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.brand)
                        .accessibilityIdentifier("duplicateReviewButton")
                    Button("Not a duplicate") {
                        DismissedDuplicate.dismiss(suggestion.flaggedID, suggestion.matchID, in: context)
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("duplicateDismissButton")
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("duplicateAccountBanner")
        }
    }

    private var netWorthSection: some View {
        Section {
            netWorthCard
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
    }

    private var netWorthCard: some View {
        let assets = total(assetGroups)
        let liabilities = -total(debtGroups) // positive magnitude
        return VStack(alignment: .leading, spacing: 12) {
            SectionLabel("Net worth")
            MoneyText(value: assets - liabilities, size: 30, weight: .bold,
                      color: balanceColor(assets - liabilities))
            if assets > 0 || liabilities > 0 {
                splitBar(assets: assets, liabilities: liabilities)
                    .accessibilityHidden(true)
                HStack(spacing: 12) {
                    legend(color: .brand, label: "Assets", value: assets)
                    Spacer()
                    legend(color: .negative, label: "Liabilities", value: liabilities)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.surface)
                .overlay(
                    LinearGradient(colors: [.brand.opacity(0.10), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        )
        .accessibilityIdentifier("accountsNetWorthCard")
    }

    /// 6pt bar split brand/negative in proportion to assets vs |liabilities|.
    /// One continuous pill: segments butt together and the whole bar is clipped to
    /// a single capsule so it reads as one pill, not two.
    private func splitBar(assets: Decimal, liabilities: Decimal) -> some View {
        GeometryReader { geo in
            let a = (assets as NSDecimalNumber).doubleValue
            let l = (liabilities as NSDecimalNumber).doubleValue
            let magnitude = max(a, 0) + max(l, 0)
            if magnitude > 0 {
                HStack(spacing: 0) {
                    if a > 0 {
                        Color.brand
                            .frame(width: max(4, geo.size.width * a / magnitude))
                    }
                    if l > 0 {
                        Color.negative
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 6)
    }

    private func legend(color: Color, label: String, value: Decimal) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 7, height: 7)
            Text("\(label) \(Money.string(value))")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.textSecondary)
        }
    }

    // MARK: Sections

    private func eyebrowSection(_ title: String, total: Decimal) -> some View {
        Section {
        } header: {
            HStack {
                SectionLabel(title)
                    .accessibilityLabel(title)
                Spacer()
                MoneyText(value: total, size: 13, weight: .semibold,
                          color: balanceColor(total))
            }
            .padding(.top, 4)
            .textCase(nil)
        }
    }

    private func typeSection(_ group: TypeGroup, flagged: Set<String>) -> some View {
        Section {
            if !collapsedTypes.contains(group.type) {
                ForEach(group.accounts) { account in
                    NavigationLink(value: account) {
                        row(account, flagged: flagged.contains(account.id))
                    }
                    .listRowBackground(Color.surface)
                    // Separator starts after the icon column (36pt icon + 12pt gap).
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 48 }
                    .accessibilityIdentifier("accountRow-\(account.id)")
                }
                // Long-press drag to rearrange, only in Custom sort mode.
                .onMove(perform: sortMode == .custom ? { from, to in
                    move(in: group, from: from, to: to)
                } : nil)
            }
        } header: {
            HStack {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                    .rotationEffect(.degrees(collapsedTypes.contains(group.type) ? -90 : 0))
                Text(group.type.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                Spacer()
                MoneyText(value: group.subtotal, size: 14, weight: .semibold,
                          color: balanceColor(group.subtotal))
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if collapsedTypes.contains(group.type) {
                    collapsedTypes.remove(group.type)
                } else {
                    collapsedTypes.insert(group.type)
                }
            }
            .accessibilityIdentifier("accountGroupHeader-\(group.type.rawValue)")
            .textCase(nil)
        }
    }

    // MARK: Rows

    /// Tint for the row's icon circle: cash green, investments blue,
    /// credit cards red, loans orange, property gold.
    static func roleColor(_ type: AccountType) -> Color {
        switch type {
        case .investment: .blue
        case .cash: .green
        case .creditCard: .negative
        case .loan: .orange
        case .property: Color(hex: "#C4A46A")
        case .other: .textSecondary
        }
    }

    private func row(_ account: Account, flagged: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Self.roleColor(account.accountType).opacity(0.10))
                Image(systemName: account.accountType.icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Self.roleColor(account.accountType))
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(account.displayName)
                        .font(.system(size: 15.5, weight: .medium))
                        .foregroundStyle(Color.textPrimary)
                        .lineLimit(1)
                    if flagged {
                        Chip("Duplicate?", color: .orange)
                            .accessibilityIdentifier("duplicateBadge-\(account.id)")
                    }
                }
                Text(account.listMeta)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            MoneyText(value: account.balance, code: account.currency, size: 15.5, weight: .semibold,
                      color: balanceColor(account.balance))
                .lineLimit(1)
                .layoutPriority(1)
        }
        .padding(.vertical, 4)
    }


    /// Persist a Custom-mode drag: rewrite the group's order indexes.
    private func move(in group: TypeGroup, from source: IndexSet, to destination: Int) {
        var reordered = group.accounts
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, account) in reordered.enumerated() {
            account.customSortIndex = index
        }
        try? context.save()
    }

    // MARK: Sync footer

    private var syncFooterSection: some View {
        Section {
        } footer: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11))
                Text(syncFooterText)
                    .font(.system(size: 12))
            }
            .foregroundStyle(Color.textTertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private var syncFooterText: String {
        guard let last = coordinator.lastSyncDate else { return "Not synced yet" }
        if Calendar.current.isDateInToday(last) {
            return "Last full sync today, \(last.formatted(date: .omitted, time: .shortened))"
        }
        return "Last full sync \(last.formatted(date: .abbreviated, time: .shortened))"
    }
}

struct AccountDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var account: Account
    @State private var editedName = ""
    @State private var balanceText = ""
    @State private var pendingDelete = false
    @State private var showDeleteConfirmation = false
    @State private var showDuplicateSheet = false
    /// Account chosen in the duplicate sheet to receive this account's history.
    @State private var pendingMergeTargetID: String?
    @Query private var allAccounts: [Account]
    @Query private var dismissedDuplicates: [DismissedDuplicate]

    /// This account's duplicate suggestion, if it's the flagged side of a pair.
    /// Only evaluated on Delete and when the sheet builds, not every render.
    private var duplicateSuggestion: DuplicateSuggestion? {
        DuplicateDetector.suggestions(accounts: allAccounts,
                                      dismissed: Set(dismissedDuplicates.map(\.key)), in: context)
            .first { $0.flaggedID == account.id }
    }

    private var transactions: [Transaction] {
        account.transactions.sorted { $0.posted > $1.posted }
    }

    private var monthGroups: [(month: Date, txns: [Transaction])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: transactions) {
            cal.dateInterval(of: .month, for: $0.posted)?.start ?? $0.posted
        }
        return grouped.map { (month: $0.key, txns: $0.value) }.sorted { $0.month > $1.month }
    }

    var body: some View {
        List {
            Section("Name") {
                TextField("Account name", text: $editedName)
                    .accessibilityIdentifier("accountNameField")
            }
            .listRowBackground(Color.surface)
            Section {
                if account.isManual {
                    // Manual accounts are user-maintained, so the balance is editable.
                    LabeledContent("Balance") {
                        TextField("0.00", text: $balanceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("accountBalanceField")
                    }
                } else {
                    LabeledContent("Balance") {
                        MoneyText(value: account.balance, code: account.currency,
                                  color: balanceColor(account.balance))
                    }
                }
                if account.accountType == .cash, let avail = account.availableBalance {
                    LabeledContent("Available") {
                        MoneyText(value: avail, code: account.currency, weight: .regular, color: .textSecondary)
                    }
                }
                Picker("Type", selection: $account.accountType) {
                    ForEach(AccountType.selectable) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .tint(Color.textPrimary)
                Toggle("Include in Net Worth", isOn: Binding(
                    get: { !account.excludeFromNetWorth },
                    set: { account.excludeFromNetWorth = !$0 }
                ))
                .tint(Color.brand)
                .accessibilityIdentifier("includeInNetWorthToggle")
                if account.isManual && account.accountType.isDebt {
                    Text("Enter the amount you owe; it's stored as a debt.")
                        .font(.caption).foregroundStyle(Color.textSecondary)
                }
            }
            .listRowBackground(Color.surface)
            if account.isManual, account.accountType == .loan, let schedule = account.loanSchedule {
                LoanScheduleSection(account: account, schedule: schedule)
            }
            Section {
                Button(role: .destructive) {
                    if duplicateSuggestion != nil {
                        showDuplicateSheet = true
                    } else {
                        showDeleteConfirmation = true
                    }
                } label: {
                    Label("Delete Account", systemImage: "trash")
                }
                .accessibilityIdentifier("deleteAccountButton")
            } footer: {
                if let note = account.source.deleteNote {
                    Text(note)
                }
            }
            .listRowBackground(Color.surface)
            if transactions.isEmpty {
                Section("Transactions") {
                    Text("No transactions in the synced window.").foregroundStyle(Color.textSecondary)
                }
                .listRowBackground(Color.surface)
            } else {
                ForEach(monthGroups, id: \.month) { group in
                    Section {
                        ForEach(group.txns) { txn in
                            NavigationLink(value: txn) {
                                TransactionRow(transaction: txn)
                            }
                            .accessibilityIdentifier("acctTxnRow-\(txn.id)")
                        }
                    } header: {
                        Text(group.month.formatted(.dateTime.month(.wide).year()))
                    }
                    .listRowBackground(Color.surface)
                }
            }
        }
        .listRowSeparatorTint(Color.hairline)
        .screenBackground()
        .navigationTitle(account.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            editedName = account.displayName
            balanceText = LoanDraft.text(account.balance.magnitude)
        }
        .onChange(of: editedName) { applyRename() }
        .onChange(of: balanceText) { applyBalance() }
        .onChange(of: account.accountType) { applyBalance() }
        .onChange(of: account.excludeFromNetWorth) { applyNetWorthInclusion() }
        .onChange(of: account.balance) { _, new in
            if Decimal(string: balanceText, locale: .current)?.magnitude != new.magnitude {
                balanceText = LoanDraft.text(new.magnitude)
            }
        }
        .confirmationDialog(
            "Delete \(account.displayName)?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Confirm Delete", role: .destructive) {
                // Pop first, then delete once the view is gone, so the detail
                // never re-renders against a deleted model.
                pendingDelete = true
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes the account and its transactions.")
        }
        // Pop only after the sheet is fully gone; dismissing both at once is
        // version-dependent and could leave pendingDelete set on a live page.
        .sheet(isPresented: $showDuplicateSheet, onDismiss: { if pendingDelete { dismiss() } }) {
            DuplicateDeleteSheet(
                account: account,
                candidates: DuplicateDetector.candidates(for: account, among: allAccounts),
                suggestedID: duplicateSuggestion?.matchID
            ) { target in
                pendingMergeTargetID = target?.id
                pendingDelete = true
            }
        }
        .onDisappear {
            if pendingDelete {
                let target = allAccounts.first { $0.id == pendingMergeTargetID }
                try? AccountMerge.delete(account, mergingInto: target, in: context)
            }
        }
    }

    /// Persist an edited balance for a manual account (ignores unparseable input).
    /// A scheduled loan re-anchors its projection instead — only when the typed
    /// amount differs, since seeding the field on appear also fires onChange.
    private func applyBalance() {
        if account.isManual, let value = Decimal(string: balanceText, locale: .current) {
            if account.accountType == .loan, account.loanSchedule != nil {
                if value.magnitude != account.balance.magnitude {
                    LoanUpdater.reanchor(account, to: value.magnitude, in: context)
                }
                return
            }
            account.balance = account.accountType.signedBalance(from: value)
        }
        try? context.save()
    }

    /// Persist the toggle and rewrite net-worth history from this account's
    /// balance rows so the graph stays smooth. All or nothing: a partial
    /// rewrite would skew past totals.
    private func applyNetWorthInclusion() {
        do {
            try NetWorthSnapshotService.stageInclusionChange(for: account, in: context)
            try context.save()
        } catch {
            context.rollback()
        }
    }

    /// Persist the edited name as a `customName` override (cleared when it's
    /// blank or matches the bank-provided name), so it survives re-syncs.
    private func applyRename() {
        let trimmed = editedName.trimmingCharacters(in: .whitespaces)
        account.customName = (trimmed.isEmpty || trimmed == account.name) ? nil : trimmed
        try? context.save()
    }
}

extension Account {
    /// Accounts-list row subtitle: the type, plus a tag for user-maintained
    /// accounts (synced ones, SimpleFin or Apple Wallet, carry no tag). Per-account
    /// sync time is dropped from the row; the overall "synced" stamp lives in the footer.
    var listMeta: String {
        let type = accountType.displayName
        let excluded = excludeFromNetWorth ? " · not in net worth" : ""
        guard source == .manual else { return type + excluded }
        return (loanSchedule != nil && accountType == .loan ? "\(type) · auto" : "\(type) · manual") + excluded
    }
}
