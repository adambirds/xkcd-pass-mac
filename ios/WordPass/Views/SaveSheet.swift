import PassphraseKit
import SwiftUI
import XKCDPassCore

struct SaveSheet: View {
    let model: AppModel
    let passphrase: Passphrase
    @Environment(\.dismiss) private var dismiss
    @State private var request = KeychainSaveRequest()
    @State private var problem: String?
    @State private var confirmReplace = false

    var body: some View {
        NavigationStack {
            Form {
                Section { PassphraseText(passphrase: passphrase, style: .title3) }
                Section {
                    Picker("Save as", selection: $request.kind) {
                        Text("Named").tag(KeychainSaveRequest.Kind.named)
                        Text("Website").tag(KeychainSaveRequest.Kind.website)
                    }
                    .pickerStyle(.segmented)
                    if request.kind == .website {
                        TextField("Website, like github.com", text: $request.website)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Username (optional)", text: $request.account)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    TextField(
                        request.kind == .website ? "Name (optional)" : "Name, like Home Wi-Fi", text: $request.name
                    )
                    .accessibilityIdentifier("saveName")
                    if request.kind == .named {
                        TextField("Account (optional)", text: $request.account)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    TextField("Notes (optional)", text: $request.notes, axis: .vertical)
                } footer: {
                    Text("Encrypted in this device's keychain. Find it under Saved in WordPass.")
                }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
            .navigationTitle("Save Passphrase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(replacing: false) }
                        .disabled(!request.isValid)
                        .accessibilityIdentifier("confirmSave")
                }
            }
            .alert("Replace the saved password?", isPresented: $confirmReplace) {
                Button("Cancel", role: .cancel) {}
                Button("Replace", role: .destructive) { save(replacing: true) }
            } message: {
                Text("There's already one with this name and account. Replacing it loses the old password.")
            }
        }
    }

    private func save(replacing: Bool) {
        do {
            try model.save(passphrase, request: request, replacing: replacing)
            dismiss()
        } catch KeychainError.duplicate {
            confirmReplace = true
        } catch {
            problem = error.localizedDescription
        }
    }
}
