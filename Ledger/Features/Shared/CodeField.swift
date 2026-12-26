import SwiftUI

/// A field for the 6-digit codes of an authenticator app.
struct CodeField: View {
    @Binding var code: String

    var body: some View {
        TextField("6-digit code", text: $code)
            .textContentType(.oneTimeCode)
            .keyboardType(.numberPad)
            .monospacedDigit()
            .onChange(of: code) { _, newValue in
                code = String(newValue.filter { ("0"..."9").contains($0) }.prefix(6))
            }
    }
}
