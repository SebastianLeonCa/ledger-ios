import SwiftUI

struct TransferView: View {
    let onCompleted: () -> Void
    @State private var model: TransferModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: Field?

    private enum Field { case amount, destination, code }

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
            .themedScreen()
            .navigationTitle("Transfer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(model.completed == nil ? "Cancel" : "Done") { dismiss() }
                    .disabled(model.isSending)
            }
        }
        // Closing mid-request would lose the key needed to retry safely.
        .interactiveDismissDisabled(model.isSending)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(28)
    }

    private var form: some View {
        Form {
            Group {
                amountSection
                destinationSection
                if model.needsCode {
                    Section {
                        CodeField(code: $model.code)
                            .focused($focusedField, equals: .code)
                    } footer: {
                        Text("""
                            Large transfers need a code from your authenticator app. Accounts without \
                            two-factor authentication can't send this amount.
                            """)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .themedRows()
            Section {
                VStack(spacing: 14) {
                    if let message = model.errorMessage {
                        ErrorText(message: message)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if model.isSending {
                        LoadingView()
                    } else {
                        Button("Send", action: send)
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(!model.canSend)
                    }
                }
                // The inset keeps the button clear of the section's rounded corners.
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                .listRowBackground(Color.clear)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(model.isSending)
        .onChange(of: model.code) {
            // The number pad has no return key and covers Send.
            if model.code.count == 6 { focusedField = nil }
        }
        .onChange(of: model.destination) { model.transferEdited() }
        .onChange(of: model.amount) { model.transferEdited() }
    }

    private var amountSection: some View {
        Section {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(model.source.currency.symbol.trimmingCharacters(in: .whitespaces))
                    .font(.system(.title, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                TextField("0.00", text: $model.amount)
                    .font(Theme.amount(.largeTitle))
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .amount)
                    .accessibilityLabel("Amount in \(model.source.currency.rawValue)")
            }
            .padding(.vertical, 4)
        } header: {
            SectionHeader(title: "Amount")
        } footer: {
            Text("Available: \(model.source.money.formatted)")
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Available: \(model.source.money.spoken)")
        }
    }

    private var destinationSection: some View {
        Section {
            HStack {
                // Grows to show the whole ID, so the user can check it before sending.
                TextField("Destination account ID", text: $model.destination, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .destination)
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in model.destination = text }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
                .tint(Theme.accent)
            }
        } header: {
            SectionHeader(title: "To")
        }
    }

    private func send() {
        // The answer may add a code field, which the keyboard would cover.
        focusedField = nil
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

        IllustratedMessage(
            kind: .sent,
            title: "Sent \(sent.formatted)",
            message: "New balance: \(balance.formatted)"
        )
    }
}
