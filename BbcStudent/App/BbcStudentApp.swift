import SwiftUI

@main
struct BbcStudentApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: AppStore

    init() {
        let appStore = AppStore()
        appStore.container.notificationManager.installForegroundDelegate()
        appStore.container.backgroundRefreshManager.register()
        _store = State(initialValue: appStore)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .background:
                        store.scheduleBackgroundRefreshIfNeeded()
                    case .active:
                        store.handleAppBecameActive()
                    case .inactive:
                        break
                    @unknown default:
                        break
                    }
                }
        }
    }
}
