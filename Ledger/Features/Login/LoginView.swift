import SwiftUI

struct LoginView: View {
    let notice: String?
    let onLogin: () -> Void
    @State private var model: LoginModel
    @FocusState private var focusedField: Field?

    private enum Field { case email, password, code }

    init(session: Session, notice: String?, onLogin: @escaping () -> Void) {
        self.notice = notice
        self.onLogin = onLogin
        _model = State(initialValue: LoginModel(session: session))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                header
                if let notice, model.errorMessage == nil {
                    Label(notice, systemImage: "info.circle")
                        .font(.callout)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.accent.opacity(0.12), in: .rect(cornerRadius: 14, style: .continuous))
                }
                VStack(spacing: 14) {
                    if model.needsCode {
                        codeField
                    } else {
                        credentialsFields
                    }
                    if let message = model.errorMessage {
                        ErrorText(message: message)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if model.isLoading {
                        LoadingView().frame(minHeight: 50)
                    } else {
                        Button(model.needsCode ? "Verify" : "Log in", action: submit)
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(!model.canSubmit)
                    }
                    Group {
                        if model.needsCode {
                            Button("Use another account", action: model.startOver)
                        } else {
                            Button("Use demo account", action: model.useDemoAccount)
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(model.isLoading)
        .onChange(of: model.code) {
            // The number pad has no return key and may cover Verify.
            if model.code.count == 6 { focusedField = nil }
        }
        .themedScreen()
    }

    private var header: some View {
        VStack(spacing: 10) {
            LoginHero()
            Text("Your money,\nalways in balance")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Ledger keeps your soles and dollars in one place.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .multilineTextAlignment(.center)
    }

    private var credentialsFields: some View {
        VStack(spacing: 0) {
            TextField("Email", text: $model.email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($focusedField, equals: .email)
                .onSubmit { focusedField = .password }
                .padding(14)
            Divider().overlay(Theme.stroke).padding(.leading, 14)
            SecureField("Password", text: $model.password)
                .textContentType(.password)
                .submitLabel(.go)
                .focused($focusedField, equals: .password)
                .onSubmit(submit)
                .padding(14)
        }
        .card(padding: 0, cornerRadius: 14)
    }

    private var codeField: some View {
        VStack(alignment: .leading, spacing: 8) {
            CodeField(code: $model.code)
                .focused($focusedField, equals: .code)
                .card(padding: 14, cornerRadius: 14)
            Text("Enter the 6-digit code from your authenticator app.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func submit() {
        focusedField = nil
        Task {
            if await model.submit() { onLogin() }
        }
    }
}

/// The wallet with a balance in each currency floating over it.
private struct LoginHero: View {
    var body: some View {
        Illustration(kind: .wallet)
            .frame(width: 220, height: 220)
            .overlay(alignment: .topLeading) { tag("S/ 2,450.00").offset(x: -48, y: 44) }
            .overlay(alignment: .topTrailing) { tag("$500.00").offset(x: 34, y: 14) }
            .dynamicTypeSize(.large)  // The tags are part of the drawing.
            .accessibilityHidden(true)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(Theme.amount(.footnote, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.surface, in: .capsule)
    }
}
