import SwiftUI

@main
struct WordPassApp: App {
    @State private var model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
        }
    }
}
