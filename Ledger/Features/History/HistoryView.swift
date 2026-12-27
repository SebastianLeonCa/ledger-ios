import SwiftUI

struct HistoryView: View {
    @State private var model: HistoryModel

    init(service: LedgerService, account: Account) {
        _model = State(initialValue: HistoryModel(service: service, accountID: account.id))
    }

    var body: some View {
        content
            .themedScreen()
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                // `.task` runs again when the view reappears: keep what is already loaded.
                if model.transactions == nil { await model.loadFirstPage() }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let transactions = model.transactions {
            if transactions.isEmpty {
                IllustratedMessage(kind: .wallet, title: "No transactions yet")
                    .refreshable { await model.loadFirstPage() }
            } else {
                list
            }
        } else if let message = model.errorMessage {
            LoadFailedView(message: message, retry: model.loadFirstPage)
        } else {
            LoadingView().padding()
        }
    }

    private var list: some View {
        List {
            ForEach(model.days) { day in
                Section {
                    ForEach(day.transactions) { TransactionRow(transaction: $0) }
                } header: {
                    SectionHeader(title: title(for: day.date))
                }
                .themedRows()
            }
            Section {
                if let message = model.errorMessage {
                    ErrorText(message: message)
                    Button("Try again") {
                        Task { await model.loadNextPage() }
                    }
                    .foregroundStyle(Theme.accent)
                } else if let cursor = model.nextCursor {
                    // Appears when the user reaches the end, and that loads the next page.
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .id(cursor)
                        .task { await model.loadNextPage() }
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .refreshable { await model.loadFirstPage() }
    }

    private func title(for day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.day().month().year())
    }
}

private struct TransactionRow: View {
    let transaction: Transaction
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Side by side doesn't fit at the accessibility text sizes.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(spacing: 12))
        let isIncoming = transaction.amount > 0

        layout {
            IconBadge(color: isIncoming ? Theme.positive : Theme.accent) {
                Image(systemName: isIncoming ? "arrow.down.left" : "arrow.up.right")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.title)
                    .font(.body.weight(.medium))
                Text(transaction.createdAt, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text((isIncoming ? "+" : "") + transaction.money.formatted)
                .font(Theme.amount(.body, weight: .semibold))
                .foregroundStyle(isIncoming ? Theme.positive : .primary)
                .accessibilityLabel(transaction.money.spoken)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private extension Transaction {
    /// The description if there is one; otherwise the type: `TRANSFER` → `Transfer`.
    var title: String {
        if let description, !description.isEmpty { return description }
        return type.capitalized
    }
}
