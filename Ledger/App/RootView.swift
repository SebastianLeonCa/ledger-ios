import SwiftUI

struct RootView: View {
    var body: some View {
        ContentUnavailableView(
            "Ledger",
            systemImage: "building.columns",
            description: Text("Accounts and transfers are coming soon.")
        )
    }
}

#Preview {
    RootView()
}
