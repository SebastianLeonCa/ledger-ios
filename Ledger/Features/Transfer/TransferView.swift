import SwiftUI

struct TransferView: View {
    let onCompleted: () -> Void
    @State private var model: TransferModel
    @Environment(\.dismiss) private var dismiss

    init(service: LedgerService, source: Account, onCompleted: @escaping () -> Void) {
        self.onCompleted = onCompleted
        _model = State(initialValue: TransferModel(service: service, source: source))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let transfer = model.completed {
                    TransferCompletedView(transfer: transfer)
                } else {
                    form
                }
            }
            .navigationTitle("Transfer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(model.completed == nil ? "Cancel" : "Done") { dismiss() }
                    .disabled(model.isSending)
            }
        }
        // Closing mid-request would lose the key needed to retry safely.
        .interactiveDismissDisabled(model.isSending)
    }

    private var form: some View {
        Form {
            Section {
                LabeledContent("Available", value: model.source.money.formatted)
            }
            Section("To") {
                HStack {
                    // Grows to show the whole ID, so the user can check it before sending.
                    TextField("Destination account ID", text: $model.destination, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    PasteButton(payloadType: String.self) { strings in
                        guard let text = strings.first else { return }
                        Task { @MainActor in model.destination = text }
                    }
                    .labelStyle(.iconOnly)
                }
            }
            Section("Amount") {
                HStack {
                    Text(model.source.currency.symbol)
                        .foregroundStyle(.secondary)
                    TextField("0.00", text: $model.amount)
                        .keyboardType(.decimalPad)
                        .monospacedDigit()
                        .accessibilityLabel("Amount")
                }
            }
            if model.needsCode {
                Section {
                    CodeField(code: $model.code)
                } footer: {
                    Text("""
                        Large transfers need a code from your authenticator app. Accounts without \
                        two-factor authentication can't send this amount.
                        """)
                }
            }
            Section {
                if model.isSending {
                    LoadingView()
                } else {
                    Button("Send", action: send)
                        .frame(maxWidth: .infinity)
                        .disabled(!model.canSend)
                }
                if let message = model.errorMessage {
                    ErrorText(message: message)
                }
            }
        }
        .disabled(model.isSending)
        .onChange(of: model.destination) { model.transferEdited() }
        .onChange(of: model.amount) { model.transferEdited() }
    }

    private func send() {
        Task {
            await model.send()
            if model.completed != nil { onCompleted() }
        }
    }
}

private struct TransferCompletedView: View {
    let transfer: Transfer

    var body: some View {
        let sent = Money(minorUnits: transfer.amount, currency: transfer.currency)
        let balance = Money(minorUnits: transfer.fromBalanceAfter, currency: transfer.currency)

        ContentUnavailableView {
            Label("Sent \(sent.formatted)", systemImage: "checkmark.circle")
        } description: {
            Text("New balance: \(balance.formatted)")
        }
    }
}
