import SwiftUI

@main
struct LanyardApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        model.sceneBecameActive()
                    } else if phase == .background {
                        model.sceneWentBackground()
                    }
                }
        }
    }
}
