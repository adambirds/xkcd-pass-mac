import SwiftUI

extension EnvironmentValues {
    /// True while the screen is being recorded or shared.
    @Entry var secretsHidden = false
}

struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.isSceneCaptured) private var isCaptured

    var body: some View {
        TabView(selection: $model.tab) {
            GenerateView(model: model)
                .tabItem { Label("Generate", systemImage: "wand.and.stars") }
                .tag(AppModel.Tab.generate)
            SavedView(model: model)
                .tabItem { Label("Saved", systemImage: "key") }
                .tag(AppModel.Tab.saved)
            HistoryView(model: model)
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(AppModel.Tab.history)
            SettingsView(model: model)
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppModel.Tab.settings)
        }
        // Nothing shows behind the lock while its window is being set up.
        .opacity(model.privacy.isLocked ? 0 : 1)
        .sheet(item: $model.pendingSave) { SaveSheet(model: model, passphrase: $0) }
        .sheet(item: $model.paywall) { ProView(store: model.store, feature: $0) }
        .environment(\.secretsHidden, model.hideWhenCaptured && isCaptured)
        .sensoryFeedback(.success, trigger: model.copyTick)
        .onOpenURL { url in
            if url.host() == "copy" { model.requestCopy() }
        }
    }
}
