# App Store Listing — FinApp

Copy/paste into App Store Connect. Character limits noted; stay under them.

## App name (max 30)
`FinApp — Private Money Tracker`  (29)

Alternatives if the name is taken:
- `FinApp: Net Worth & Budget` (27)
- `FinApp — On-Device Finance` (26)

## Subtitle (max 30)
`Net worth, spending, on device` (30)

## Promotional text (max 170, editable anytime without review)
`Your accounts, transactions, categories, recurring bills, and net-worth history in one private place. All data stays on your iPhone — no account, no tracking, no servers.`  (168)

## Description (max 4000)
FinApp is a personal-finance app built around one idea: your money data should
stay on your phone.

Connect your bank through SimpleFin and FinApp pulls in your accounts and
transactions, then organizes them into a clear picture of where your money goes —
without sending your financial data to any server we run. There's no account to
create and nothing to track.

WHAT YOU GET

• Net worth at a glance — every account in one balance, with a history graph you
  can scrub through across time ranges from a month to all time. Leave out any
  account you track but don't own outright, like a shared joint account.
• Automatic categories — transactions are sorted into Groceries, Dining,
  Transport, Subscriptions, and more, with rules you can tune and a Dashboard
  list that curates itself around where you actually spend.
• Spending insight — see your top categories each month and a six-month trend.
• Budgets — set a monthly limit per category and track it right on your
  Dashboard, with an alert the moment you go over.
• Quick review — file uncategorized charges in seconds with a swipe-to-categorize
  flow that suggests the right category for you.
• Recurring bills — FinApp spots subscriptions and repeating charges, flags price
  increases, and a calendar view shows what's due when.
• Transactions, searchable — one filter for category, month, and income vs.
  spending, with active filters shown as chips; attach your own notes to any
  charge and export everything to CSV.
• Accounts, your way — group by type, collapse and sort sections, rename
  accounts, and add manual accounts (property, loans, cash) alongside synced
  ones.

PRIVATE BY DESIGN

• Your data is stored only on your device, in an encrypted local database.
• No analytics, no ads, no third-party tracking SDKs.
• The only network connection is to SimpleFin Bridge, to fetch the data you ask
  for.
• Lock the app behind Face ID or your passcode.
• Clear all local data anytime, right from Settings.

JUST LOOKING?

Tap "Preview with sample data" in Settings to explore the whole app with realistic
example data — no bank connection needed.

FinApp requires a SimpleFin account to connect your bank. SimpleFin is a separate
service; see https://simplefin.org. 

Instructions on how to setup SimpleFin with the FinApp app can be found here:
https://normanhoang.github.io/fin_app/simplefin-setup

## Keywords (max 100 chars, comma-separated, no spaces after commas)
`budget,finance,money,net worth,spending,expense,tracker,bank,accounts,bills,subscriptions,private,simplefin`  (99)

## Support URL
`https://normanhoang.github.io/fin_app/support`  (after Pages is enabled)

## Marketing URL (optional)
`https://normanhoang.github.io/fin_app/`

## Privacy Policy URL
`https://normanhoang.github.io/fin_app/privacy`

## What's New (version 1.12.1)
`Smoother net worth graph:

• Scrubbing through your net-worth history now follows your finger smoothly,
  even across a full year or all time. Before, it could lag and stutter on
  longer ranges.`

## What's New (version 1.12.0)
`Choose which accounts count toward your net worth:

• New "Include in Net Worth" switch on every account. Turn it off for an account
  you want to see but not count — a shared joint account, say. It stays in your
  Accounts list, marked "not in net worth", and drops out of every net-worth
  total — your net-worth history too, so the graph doesn't jump.`

## What's New (version 1.11.2)
`New spending categories, plus a fix for missing page titles:

• Six new categories: Pet, Donations, Personal Care, Fitness, Fees & Charges,
  and Auto. FinApp files matching charges into them automatically — vet bills,
  gym memberships, overdraft fees, oil changes, and more.
• The title bar at the top of Dashboard, Recurring, and Settings stays put now.
  After moving between tabs on iOS 27, it could disappear, along with its
  buttons.`

## What's New (version 1.11.1)
`A fix for Apple Card, plus duplicate cleanup:

• Apple Card balances from Apple Wallet show as owed again. A recent iOS update
  flipped how Wallet reports them, so some cards appeared as a positive balance.
• Added an account you were already tracking? FinApp spots likely duplicates
  and, when you delete the old one, merges its history so your net worth
  doesn't dip.`

## What's New (version 1.11.0)
`Apple Wallet, self-updating loans, and duplicate cleanup:

• Apple Card, Apple Cash, and Savings now import straight from Apple Wallet on
  your iPhone — no bank login, no reconnecting. Connect it in Settings.
• Already tracking Apple Card through SimpleFin? FinApp offers to merge the two,
  keeping your history, renames, and categories.
• Loans can keep their own balance current: add your rate, monthly payment, and
  escrow, and the balance steps down on each payment date. Log extra principal
  payments whenever you make them.
• Added an account you were already tracking? FinApp spots likely duplicates
  and, when you delete the old one, merges its history so your net worth
  doesn't dip.`

## What's New (version 1.10.0)
`A couple of small fixes to manual accounts:

• Enter balances with the number pad — no more typing a minus sign for debts,
  the account type sets the sign for you.
• The "Other" account type is gone; existing Other accounts move to Cash
  automatically.`

## What's New (version 1.7.0)
`A fresh look across the whole app, plus a few things you asked for:

• Budgets on your Dashboard — set a monthly limit per category, see at-a-glance
  progress rings, and get an alert when you go over (dismiss it for the month
  with a tap).
• Review uncategorized charges fast — a new swipe-to-file flow suggests the right
  category and clears your backlog in seconds.
• Simpler filtering — one filter button opens category, month, and
  income/expenses in a single popup, and your active filters show as chips under
  the search bar.
• Export your transactions to CSV, right from Settings.
• Cleaner Accounts, Recurring, and Add Account screens throughout.`

## App Review notes (paste into "Notes" for the reviewer)
FinApp connects to a user's bank through SimpleFin, which requires a user-provided
setup token, so there are no demo bank credentials to share. To review full
functionality without a connection: open the Settings tab and tap "Preview with
sample data" — this loads realistic example accounts, transactions, categories,
and recurring bills so every screen is populated. "Clear all local data" in
Settings removes it again.

Apple Wallet (FinanceKit): the "Connect Apple Wallet" card in Settings imports
Apple Card, Apple Cash, and Apple Savings through Apple's FinanceKit. It needs a
physical iPhone (iOS 17.4 or later) with at least one of those accounts set up in
Wallet; the card does not appear in the Simulator, and the sample data above does
not include Wallet accounts. Tapping "Connect Apple Wallet" shows the system
permission sheet; the data is read and stored only on the device.

Loans: Accounts tab → + → Loan → turn on "Auto-calculate balance" to enter a rate,
monthly payment, and escrow; the balance then updates on each payment date.
