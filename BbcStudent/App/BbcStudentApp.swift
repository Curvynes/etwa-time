import SwiftUI

@main
struct BbcStudentApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootTabView(store: store)
        }
    }
}
