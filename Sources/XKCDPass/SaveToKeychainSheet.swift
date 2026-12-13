import XKCDPassCore
import PassphraseKit
import SwiftUI

/// Saves a passphrase to the login keychain, either under a name (a generic
/// password) or as a website login (an internet password).
struct SaveToKeychainSheet: View {
    @Bindable var model: AppModel
    let passphrase: Passphrase
    @Environment(\.dismiss) private var dismiss
    @State private var request = KeychainSaveRequest()
    @State private var error: String?
    @State private var confirmReplace = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Save to Keychain")
                    .font(.title2.bold())
                PassphraseText(passphrase: passphrase)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            }
            .padding([.horizontal, .top], 20)

            Form {
                Picker("Save as", selection: $request.kind) {
                    Text("A named password").tag(KeychainSaveRequest.Kind.named)
                    Text("A website login").tag(KeychainSaveRequest.Kind.website)
                }
                .pickerStyle(.segmented)

                if request.kind == .website {
                    TextField("Website", text: $request.website, prompt: Text("github.com"))
                        .focused($focused)
                        .textContentType(.URL)
                    TextField("Username", text: $request.account, prompt: Text("Optional"))
                        .textContentType(.username)
                    TextField("Name", text: $request.name, prompt: Text(request.websiteURL?.host() ?? "Optional"))
                } else {
                    TextField("Name", text: $request.name, prompt: Text("Home Wi-Fi, Backup disk…"))
                        .focused($focused)
                    TextField("Account", text: $request.account, prompt: Text("Optional"))
                        .textContentType(.username)
                }
                TextField("Notes", text: $request.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(2...4)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            Text(footnote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)

            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save(replacing: false) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!request.isValid)
            }
            .padding(20)
        }
        .frame(width: 480)
        .onAppear { focused = true }
        .onChange(of: request.kind) { focused = true }
        .confirmationDialog(
            "Replace the existing Keychain item?", isPresented: $confirmReplace
        ) {
            Button("Replace", role: .destructive) { save(replacing: true) }
        } message: {
            Text("An item for \(targetDescription) is already in your keychain. Replacing it loses its current password.")
        }
    }

    private var footnote: String {
        switch request.kind {
        case .named:
            "Saved as an application password in your login keychain. Find it in Keychain Access by its name."
        case .website:
            "Saved as an internet password for the site in your login keychain, where Keychain Access and apps that read website logins can find it."
        }
    }

    private var targetDescription: String {
        let account = request.account.trimmingCharacters(in: .whitespaces)
        let target = request.kind == .website ? (request.websiteURL?.host() ?? request.website) : request.trimmedName
        return account.isEmpty ? "“\(target)”" : "“\(target)” (\(account))"
    }

    private func save(replacing: Bool) {
        do {
            try model.saveToKeychain(passphrase, request: request, replacing: replacing)
            Toast.show("Saved to Keychain", symbol: "key.fill")
            dismiss()
        } catch KeychainError.duplicate {
            confirmReplace = true
        } catch {
            self.error = error.localizedDescription
        }
    }
}
