import SwiftUI

struct AccountsView: View {
    let service: LedgerService
    let onLogOut: () async -> Void
    @State private var model: AccountsModel
    @State private var transferSource: Account?
    @State private var isLoggingOut = false

    init(service: LedgerService, onLogOut: @escaping () async -> Void) {
        self.service = service
        self.onLogOut = onLogOut
        _model = State(initialValue: AccountsModel(service: service))
    }

    var body: some View {
        NavigationStack {
            content
                .themedScreen()
                .navigationTitle("Accounts")
                .toolbar {
                    Button("Log out") {
                        isLoggingOut = true
                        Task {
                            await onLogOut()
                            isLoggingOut = false
                        }
                    }
                    .disabled(isLoggingOut)
                }
                .navigationDestination(for: Account.self) { account in
                    HistoryView(service: service, account: account)
                }
        }
        .task { await model.load() }
        .sheet(item: $transferSource) { account in
            TransferView(service: service, source: account) {
                Task { await model.load() }
            }
        }
        .alert(
            model.actionError ?? "",
            isPresented: Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })
        ) {}
    }

    @ViewBuilder
    private var content: some View {
        if let accounts = model.accounts {
            if accounts.isEmpty {
                IllustratedMessage(kind: .wallet, title: "No accounts yet")
                    .refreshable { await model.load() }
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(accounts) { account in
                            AccountCard(
                                account: account,
                                isDepositing: model.depositingAccountID == account.id,
                                onTransfer: { transferSource = account },
                                onAddTestMoney: { Task { await model.addTestMoney(to: account) } }
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .refreshable { await model.load() }
            }
        } else if let message = model.loadError {
            LoadFailedView(message: message, retry: model.load)
        } else {
            LoadingView().padding()
        }
    }
}

private struct AccountCard: View {
    let account: Account
    let isDepositing: Bool
    let onTransfer: () -> Void
    let onAddTestMoney: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            balance
            actions
            Divider().overlay(Theme.stroke)
            Button(action: onAddTestMoney) {
                Label(isDepositing ? "Adding…" : "Add test money", systemImage: "plus")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
            }
            .foregroundStyle(Theme.accent)
            .disabled(isDepositing)
            .accessibilityLabel("Add test money to \(account.currency.rawValue) account")
            .padding(.vertical, -10)
        }
        .card()
    }

    private var balance: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(color: account.currency.color) {
                    Text(account.currency.symbol.trimmingCharacters(in: .whitespaces))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.currency.name)
                        .font(.body.weight(.medium))
                    Text(account.currency.rawValue)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Text(account.money.formatted)
                .font(Theme.amount(.largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(.smooth, value: account.balance)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Balance: \(account.money.spoken)")
    }

    private var actions: some View {
        // Three in a row don't fit at the accessibility text sizes.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        // Each account repeats these buttons, so their labels say which account they act on.
        return layout {
            Button(action: onTransfer) {
                TileLabel(title: "Transfer", systemImage: "arrow.up.right")
            }
            .buttonStyle(TileButtonStyle(isPrimary: true))
            .accessibilityLabel("Transfer from \(account.currency.rawValue) account")

            NavigationLink(value: account) {
                TileLabel(title: "History", systemImage: "clock")
            }
            .buttonStyle(TileButtonStyle())
            .accessibilityLabel("History of \(account.currency.rawValue) account")

            CopyIDButton(account: account)
        }
    }
}

private struct TileLabel: View {
    let title: String
    let systemImage: String
    @ScaledMetric(relativeTo: .subheadline) private var iconHeight: CGFloat = 24

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .imageScale(.large)
                .frame(height: iconHeight)  // Symbols differ in height; the tiles shouldn't.
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

private struct CopyIDButton: View {
    let account: Account
    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = account.id.apiString
            AccessibilityNotification.Announcement("Copied").post()
            copies += 1
        } label: {
            TileLabel(title: isCopied ? "Copied" : "Copy ID", systemImage: isCopied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(TileButtonStyle())
        .sensoryFeedback(.success, trigger: copies)
        .accessibilityLabel("Copy my \(account.currency.rawValue) account ID")
        .task(id: copies) {
            guard copies > 0 else { return }
            isCopied = true
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isCopied = false }
        }
    }
}

private extension Currency {
    var name: String {
        switch self {
        case .pen: "Peruvian soles"
        case .usd: "US dollars"
        }
    }

    var color: Color {
        switch self {
        case .pen: Theme.accent
        case .usd: Theme.positive
        }
    }
}
