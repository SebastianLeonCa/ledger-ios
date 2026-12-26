import SwiftUI

struct LoginView: View {
    let notice: String?
    let onLogin: () -> Void
    @State private var model: LoginModel

    init(session: Session, notice: String?, onLogin: @escaping () -> Void) {
        self.notice = notice
        self.onLogin = onLogin
        _model = State(initialValue: LoginModel(session: session))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let notice, model.errorMessage == nil {
                    Text(notice).foregroundStyle(.secondary)
                }
                if model.needsCode {
                    codeSection
                } else {
                    credentialsSection
                }
                submitSection
            }
            .navigationTitle("Ledger")
            .disabled(model.isLoading)
        }
    }

    private var credentialsSection: some View {
        Section {
            TextField("Email", text: $model.email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Password", text: $model.password)
                .textContentType(.password)
                .onSubmit(submit)
        } footer: {
            Button("Use demo account", action: model.useDemoAccount)
                .font(.footnote)
                .frame(minHeight: 44)
        }
    }

    private var codeSection: some View {
        Section {
            CodeField(code: $model.code)
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Enter the 6-digit code from your authenticator app.")
                Button("Use another account", action: model.startOver)
                    .font(.footnote)
                    .frame(minHeight: 44)
            }
        }
    }

    private var submitSection: some View {
        Section {
            if model.isLoading {
                LoadingView()
            } else {
                Button(model.needsCode ? "Verify" : "Log in", action: submit)
                    .frame(maxWidth: .infinity)
                    .disabled(!model.canSubmit)
            }
            if let message = model.errorMessage {
                ErrorText(message: message)
            }
        }
    }

    private func submit() {
        Task {
            if await model.submit() { onLogin() }
        }
    }
}
