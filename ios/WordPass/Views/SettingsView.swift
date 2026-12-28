import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.store.isPro {
                        Label("WordPass Pro is unlocked", systemImage: "checkmark.seal.fill")
                    } else {
                        Button("Unlock WordPass Pro", systemImage: "key.fill") { model.paywall = .profiles }
                        Button("Restore Purchase") { Task { await model.store.restore() } }
                            .disabled(model.store.isBusy)
                    }
                } footer: {
                    if let message = model.store.message { Text(message) }
                }
                Section {
                    Toggle("Lock WordPass", isOn: lock)
                    Toggle("Hide While Screen Is Shared", isOn: $model.hideWhenCaptured)
                } header: {
                    Text("Privacy")
                } footer: {
                    Text(model.privacy.problem ?? "The lock uses Face ID, Touch ID or your passcode. Passphrases are hidden on screen while it's recorded or mirrored; screenshots aren't blocked.")
                }
                Section {
                    Picker("Clear After", selection: $model.clearClipboardAfter) {
                        Text("30 seconds").tag(30)
                        Text("1 minute").tag(60)
                        Text("2 minutes").tag(120)
                        Text("5 minutes").tag(300)
                        Text("Never").tag(0)
                    }
                    Toggle("Share With Your Other Devices", isOn: $model.shareClipboard)
                } header: {
                    Text("Clipboard")
                } footer: {
                    Text("Sharing lets you paste a copied passphrase on your other Apple devices.")
                }
                if model.store.isPro {
                    Section {
                        Toggle("Keep History", isOn: $model.keepHistory)
                    } footer: {
                        Text("Turning this off deletes the history.")
                    }
                }
                Section("About") {
                    NavigationLink("Questions and Answers") { ArticleView(title: "Questions", sections: AppText.faq) }
                    NavigationLink("Privacy Policy") { ArticleView(title: "Privacy", sections: AppText.privacy) }
                    NavigationLink("Credits") { ArticleView(title: "Credits", sections: AppText.credits) }
                    LabeledContent(
                        "Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
                }
            }
            .navigationTitle("Settings")
        }
    }

    private var lock: Binding<Bool> {
        Binding { model.privacy.requiresUnlock } set: { on in
            Task { await model.privacy.setRequiresUnlock(on) }
        }
    }
}

struct ArticleView: View {
    let title: String
    let sections: [(heading: String, text: String)]

    var body: some View {
        List {
            ForEach(sections, id: \.heading) { section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.heading).font(.headline)
                    Text(section.text).foregroundStyle(.secondary).textSelection(.enabled)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum AppText {
    static let faq: [(heading: String, text: String)] = [
        ("Why use words?", "A few random words are easier to remember and type than a jumble of symbols, and just as hard to guess when there are enough of them."),
        ("What are bits of entropy?", "They measure how many guesses an attacker would need. Each extra bit doubles the work. WordPass counts only the random choices, and assumes the attacker knows your word list and settings."),
        ("Where are my passwords kept?", "In this device's keychain, encrypted by iOS. WordPass doesn't use the internet to make or store passphrases."),
        ("Do they show in Apple's Passwords app?", "No. Passwords you save here stay in WordPass."),
        ("Do they sync to my other devices?", "No. An encrypted device backup includes them, so they can move with you to a new iPhone or iPad."),
        ("What if I delete WordPass?", "Copy anything you need first. iOS may keep saved passwords for when you reinstall, but don't rely on it."),
        ("How do I use Pro on another device?", "Install WordPass with the same Apple Account, then tap Restore Purchase in Settings."),
    ]

    static let privacy: [(heading: String, text: String)] = [
        ("What we collect", "Nothing. WordPass has no accounts, ads, analytics or tracking, and ADB Software Solutions never receives your passphrases."),
        ("What stays on your device", "Saved passwords and history are encrypted in the keychain. Your options and profiles are stored in the app."),
        ("Purchases", "Apple handles the WordPass Pro purchase under its own privacy policy. We don't see your payment details."),
        ("Face ID and Touch ID", "iOS checks your face, fingerprint or passcode and only tells WordPass whether it matched."),
        ("Contact", "enquiries@adbsoftwaresolutions.co.uk"),
    ]

    static let credits: [(heading: String, text: String)] = [
        ("Word lists", "EFF word lists by the Electronic Frontier Foundation (eff.org/dice), licensed under CC BY 3.0, with a few unsuitable words left out."),
        ("Original generator", bsd),
    ]

    private static let bsd = """
        Parts are based on XKCD-password-generator.

        Copyright (c) 2011 - 2019, Steven Tobin and Contributors. All rights reserved.

        Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

        • Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.

        • Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

        • Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.

        THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDERS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
        """
}
