import SwiftUI

/// A spinner that explains itself if it takes long: the free server sleeps when idle and needs
/// about a minute to start.
struct LoadingView: View {
    @State private var isSlow = false

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            if isSlow {
                Text("Waking up the server… This can take a minute or two.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .task {
            try? await Task.sleep(for: .seconds(4))
            isSlow = !Task.isCancelled
        }
    }
}

struct LoadFailedView: View {
    let message: String
    let retry: () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") {
                Task { await retry() }
            }
        }
    }
}

struct ErrorText: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .font(.callout)
            .foregroundStyle(.red)
            .onChange(of: message, initial: true) {
                // VoiceOver doesn't notice text that appears away from the focused control.
                AccessibilityNotification.Announcement(message).post()
            }
    }
}
