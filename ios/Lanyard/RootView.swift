import SwiftUI

/// The whole app: the paper home screen. Settings and Add a device open as sheets,
/// and devices push their own screen, like Tether.
struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            ShareView()
        }
        .tint(Theme.ink)
    }
}
