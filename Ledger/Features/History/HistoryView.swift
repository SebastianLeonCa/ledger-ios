import SwiftUI

struct HistoryView: View {
    @State private var model: HistoryModel

    init(service: LedgerService, account: Account) {
        _model = State(initialValue: HistoryModel(service: service, accountID: account.id))
    }

    var body: some View {
        content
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
            List {
                ForEach(transactions) { TransactionRow(transaction: $0) }
                if let message = model.errorMessage {
                    ErrorText(message: message)
                    Button("Try again") {
                        Task { await model.loadNextPage() }
                    }
                } else if let cursor = model.nextCursor {
                    // Appears when the user reaches the end, and that loads the next page.
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .id(cursor)
                        .task { await model.loadNextPage() }
                }
            }
            .listStyle(.plain)
            .overlay {
                if transactions.isEmpty {
                    ContentUnavailableView("No transactions yet", systemImage: "tray")
                }
            }
            .refreshable { await model.loadFirstPage() }
        } else if let message = model.errorMessage {
            LoadFailedView(message: message, retry: model.loadFirstPage)
        } else {
            LoadingView().padding()
        }
    }
}

private struct TransactionRow: View {
    let transaction: Transaction
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Side by side doesn't fit at the accessibility text sizes.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))

        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(transaction.title)
                Text(transaction.createdAt, format: .dateTime.day().month().year().hour().minute())
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text((transaction.amount > 0 ? "+" : "") + transaction.money.formatted)
                .monospacedDigit()
                .foregroundStyle(transaction.amount > 0 ? Color.accentColor : .primary)
                .accessibilityLabel(transaction.money.spoken)
        }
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
