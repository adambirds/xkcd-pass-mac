import XKCDPassCore
import SwiftUI

/// Top of the options pane: pick a profile, save changes to it, or manage
/// profiles.
struct ProfileSection: View {
    @Bindable var model: AppModel
    @State private var naming: Naming?
    @State private var nameText = ""
    @State private var confirmDelete = false

    private enum Naming: Identifiable {
        case new, rename
        var id: Self { self }
    }

    var body: some View {
        Section("Profile") {
            HStack {
                Picker("Profile", selection: selection) {
                    if model.activeProfile == nil {
                        Text("Custom").tag(Profile.ID?.none)
                        Divider()
                    }
                    ForEach(model.profiles) { profile in
                        Text(profile.name).tag(Profile.ID?.some(profile.id))
                    }
                }
                .labelsHidden()

                Menu {
                    Button("Save as New Profile…") { startNaming(.new) }
                    if let profile = model.activeProfile {
                        Button("Rename “\(profile.name)”…") { startNaming(.rename) }
                        Button("Delete “\(profile.name)”…", role: .destructive) { confirmDelete = true }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Manage profiles")
            }

            if model.isProfileModified, let profile = model.activeProfile {
                HStack {
                    Label("Changed from “\(profile.name)”", systemImage: "pencil.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Revert") { model.revertToActiveProfile() }
                    Button("Update") { model.updateActiveProfile() }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)
            }
        }
        .alert(naming == .rename ? "Rename Profile" : "New Profile", isPresented: isNaming, presenting: naming) { mode in
            TextField("Name", text: $nameText)
            Button(mode == .rename ? "Rename" : "Save") {
                switch mode {
                case .new: model.saveAsNewProfile(named: nameText)
                case .rename: if let id = model.activeProfileID { model.renameProfile(id, to: nameText) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { mode in
            Text(mode == .new ? "Saves the current options and word list under a name." : "")
        }
        .confirmationDialog(
            "Delete the profile “\(model.activeProfile?.name ?? "")”?", isPresented: $confirmDelete
        ) {
            Button("Delete", role: .destructive) {
                if let id = model.activeProfileID { model.deleteProfile(id) }
            }
        } message: {
            Text("Your current options stay as they are.")
        }
    }

    private var selection: Binding<Profile.ID?> {
        Binding { model.activeProfileID } set: { id in
            if let id { model.applyProfile(id) }
        }
    }

    private var isNaming: Binding<Bool> {
        Binding { naming != nil } set: { if !$0 { naming = nil } }
    }

    private func startNaming(_ mode: Naming) {
        nameText = mode == .rename ? model.activeProfile?.name ?? "" : ""
        naming = mode
    }
}

/// The profile list for the Passphrase menu and the menu bar item.
struct ProfileMenu: View {
    @Bindable var model: AppModel

    var body: some View {
        Picker("Profile", selection: Binding(
            get: { model.activeProfileID },
            set: { if let id = $0 { model.applyProfile(id) } }
        )) {
            ForEach(model.profiles) { profile in
                Text(profile.name).tag(Profile.ID?.some(profile.id))
            }
        }
    }
}
