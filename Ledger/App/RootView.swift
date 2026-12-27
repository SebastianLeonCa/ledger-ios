import SwiftUI

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .launching:
                ProgressView().themedScreen()
            case .loggedOut:
                LoginView(session: model.session, notice: model.notice, onLogin: model.didLogIn)
            case .loggedIn:
                AccountsView(service: model.service, onLogOut: model.logOut)
            }
        }
        .task { await model.run() }
        .alert("Couldn't log out. Please try again.", isPresented: $model.logOutFailed) {}
    }
}
