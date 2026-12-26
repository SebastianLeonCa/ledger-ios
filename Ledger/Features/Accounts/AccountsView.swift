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
            List(accounts) { account in
                AccountSection(
                    account: account,
                    isDepositing: model.depositingAccountID == account.id,
                    onTransfer: { transferSource = account },
                    onAddTestMoney: { Task { await model.addTestMoney(to: account) } }
                )
            }
            .overlay {
                if accounts.isEmpty {
                    ContentUnavailableView("No accounts yet", systemImage: "tray")
                }
            }
            .refreshable { await model.load() }
        } else if let message = model.loadError {
            LoadFailedView(message: message, retry: model.load)
        } else {
            LoadingView().padding()
        }
    }
}

private struct AccountSection: View {
    let account: Account
    let isDepositing: Bool
    let onTransfer: () -> Void
    let onAddTestMoney: () -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(account.currency.rawValue)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(account.money.formatted)
                    .font(.largeTitle.weight(.semibold))
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)

            Button("Transfer", action: onTransfer)
            NavigationLink("History", value: account)
            CopyIDButton(id: account.id)
        } footer: {
            Button(isDepositing ? "Adding…" : "Add test money", action: onAddTestMoney)
                .font(.footnote)
                .disabled(isDepositing)
        }
    }
}

private struct CopyIDButton: View {
    let id: UUID
    @State private var copies = 0
    @State private var isCopied = false

    var body: some View {
        Button(isCopied ? "Copied" : "Copy my account ID") {
            UIPasteboard.general.string = id.apiString
            copies += 1
        }
        .task(id: copies) {
            guard copies > 0 else { return }
            isCopied = true
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isCopied = false }
        }
    }
}
