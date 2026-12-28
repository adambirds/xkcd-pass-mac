import PassphraseKit
import SwiftUI
import XKCDPassCore

struct GenerateView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationStack {
            Form {
                if let entropy = model.entropy {
                    Section { StrengthView(entropy: entropy, model: model) }
                }
                if !model.alternatives.isEmpty {
                    Section {
                        ForEach(model.alternatives) { SuggestionRow(model: model, passphrase: $0) }
                    } header: {
                        Text("More suggestions")
                    } footer: {
                        Text("Tap one to use it.")
                    }
                }
                ProfileSection(model: model)
                OptionsSections(model: model)
            }
            .safeAreaInset(edge: .top, spacing: 0) { PassphraseCard(model: model) }
            .navigationTitle("WordPass")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Pinned above the options, so changes show straight away.
private struct PassphraseCard: View {
    let model: AppModel
    @State private var showCopied = false

    var body: some View {
        VStack(spacing: 14) {
            Group {
                if let current = model.current {
                    PassphraseText(passphrase: current, style: .title2)
                        .accessibilityIdentifier("passphrase")
                } else {
                    Label(model.problem ?? "No passphrase", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)

            HStack(spacing: 10) {
                Button {
                    if let current = model.current { model.copy(current) }
                } label: {
                    Label(showCopied ? "Copied" : "Copy", systemImage: showCopied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("copy")
                Button("New", systemImage: "arrow.clockwise") { model.regenerate() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("new")
                Button("Save", systemImage: "key") { model.pendingSave = model.current }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("save")
            }
            .controlSize(.large)
            .lineLimit(1)
            .disabled(model.current == nil)
        }
        .padding()
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .task(id: model.copyTick) {
            guard model.copyTick > 0 else { return }
            showCopied = true
            try? await Task.sleep(for: .seconds(1.5))
            showCopied = false
        }
    }
}

private struct StrengthView: View {
    let entropy: Entropy
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(entropy.strength.title).font(.headline)
                Spacer()
                Text("\(Int(entropy.bits.rounded())) bits").foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: entropy.meterFraction)
                .tint(entropy.strength.colour)
                .accessibilityHidden(true)
            Text("Takes about **\(entropy.crackTimeDescription)** to crack offline at 10 billion guesses a second, even if the attacker knows your settings.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if entropy.strength < .good {
                Label(
                    model.options.wordCount < 6 ? "Add a word or two to make it stronger." : "Use a longer word list or add digits.",
                    systemImage: "lightbulb"
                )
                .font(.footnote)
                .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct SuggestionRow: View {
    let model: AppModel
    let passphrase: Passphrase

    var body: some View {
        HStack {
            Button { model.promote(passphrase) } label: {
                PassphraseText(passphrase: passphrase, style: .callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button("Copy", systemImage: "doc.on.doc") { model.copy(passphrase) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }
}

// MARK: - Profiles

private struct ProfileSection: View {
    let model: AppModel
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Section("Profile") {
            Picker("Profile", selection: selection) {
                if model.activeProfile == nil { Text("None").tag(Profile.ID?.none) }
                ForEach(model.profiles) { Text($0.name).tag(Optional($0.id)) }
            }
            if model.isProfileModified, let profile = model.activeProfile {
                Button("Save Changes to “\(profile.name)”") { model.updateActiveProfile() }
                Button("Undo Changes") { model.applyProfile(profile.id) }
            }
            Button("Save as New Profile…") {
                guard model.canAddProfile || model.requirePro(.profiles) else { return }
                name = ""
                naming = true
            }
            NavigationLink("Manage Profiles") { ManageProfilesView(model: model) }
        }
        .alert("New Profile", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.addProfile(named: name) }
        } message: {
            Text("Saves the current options and word list.")
        }
    }

    private var selection: Binding<Profile.ID?> {
        Binding { model.activeProfileID } set: { if let id = $0 { model.applyProfile(id) } }
    }
}

private struct ManageProfilesView: View {
    let model: AppModel
    @State private var renaming: Profile?
    @State private var name = ""

    var body: some View {
        List {
            ForEach(model.profiles) { profile in
                Button(profile.name) {
                    name = profile.name
                    renaming = profile
                }
                .foregroundStyle(.primary)
                .accessibilityHint("Renames this profile")
            }
            .onDelete { model.deleteProfiles(at: $0) }
            .onMove { model.moveProfiles(from: $0, to: $1) }
        }
        .navigationTitle("Profiles")
        .toolbar { EditButton() }
        .alert("Rename Profile", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { if let renaming { model.renameProfile(renaming.id, to: name) } }
        }
    }
}

// MARK: - Options

private struct OptionsSections: View {
    @Bindable var model: AppModel
    @State private var importing = false
    @State private var importProblem: String?

    var body: some View {
        Section("Words") {
            Stepper(value: $model.options.wordCount, in: PassphraseOptions.wordCountRange) {
                LabeledContent("Words", value: "\(model.options.wordCount)")
            }
            Menu {
                ForEach(BuiltInWordList.allCases) { list in
                    Button { model.choose(list) } label: {
                        if model.wordSource == .builtIn(list) {
                            Label(list.appTitle, systemImage: "checkmark")
                        } else if !AppModel.freeWordLists.contains(list), !model.store.isPro {
                            Label(list.appTitle, systemImage: "lock")
                        } else {
                            Text(list.appTitle)
                        }
                    }
                }
                Divider()
                Button("Import a List…", systemImage: model.store.isPro ? "square.and.arrow.down" : "lock") {
                    if model.requirePro(.wordLists) { importing = true }
                }
            } label: {
                LabeledContent("Word list") {
                    HStack(spacing: 4) {
                        Text(listName).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                }
            }
            .foregroundStyle(.primary)
            Stepper(value: minLength, in: PassphraseOptions.lengthRange) {
                LabeledContent("Shortest word", value: "\(model.options.minLength) letters")
            }
            Stepper(value: maxLength, in: PassphraseOptions.lengthRange) {
                LabeledContent("Longest word", value: "\(model.options.maxLength) letters")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText]) { result in
            do {
                try model.importWordList(from: result.get())
            } catch {
                importProblem = error.localizedDescription
            }
        }
        .alert(
            "Couldn't Import the List",
            isPresented: Binding { importProblem != nil } set: { if !$0 { importProblem = nil } }
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importProblem ?? "")
        }

        Section("Style") {
            Picker("Case", selection: $model.options.caseStyle) {
                ForEach(CaseStyle.allCases) { Text($0.title).tag($0) }
            }
            SeparatorPicker(separator: $model.options.separator)
            Stepper(value: $model.options.digitCount, in: PassphraseOptions.digitCountRange) {
                LabeledContent("Digits at the end", value: "\(model.options.digitCount)")
            }
            Toggle("Symbol at the end", isOn: $model.options.appendSymbol)
        }

        Section {
            Stepper(value: $model.alternativeCount, in: 0...10) {
                LabeledContent("Extra suggestions", value: "\(model.alternativeCount)")
            }
            Button("Reset Options") { model.resetOptions() }
                .disabled(model.options == PassphraseOptions() && model.wordSource == .builtIn(.effLong))
        }
    }

    private var listName: String {
        switch model.wordSource {
        case .builtIn(.effLong): "EFF long"
        case .builtIn(.effShort): "EFF short"
        case .builtIn(.effSpecial): "EFF special"
        case .custom(let name): name
        }
    }

    // Moving one end of the range past the other drags the other along.
    private var minLength: Binding<Int> {
        Binding { model.options.minLength } set: { value in
            var options = model.options
            options.minLength = value
            options.maxLength = max(options.maxLength, value)
            model.options = options
        }
    }

    private var maxLength: Binding<Int> {
        Binding { model.options.maxLength } set: { value in
            var options = model.options
            options.maxLength = value
            options.minLength = min(options.minLength, value)
            model.options = options
        }
    }
}

private struct SeparatorPicker: View {
    @Binding var separator: Separator

    private enum Choice: Hashable { case fixed(Separator), custom }
    private static let presets: [(String, Separator)] = [
        ("Nothing", .none), ("Hyphen  -", .hyphen), ("Underscore  _", .underscore), ("Full stop  .", .period),
        ("Space", .space), ("Random symbol", .randomSymbol), ("Random digit", .randomDigit),
    ]

    var body: some View {
        Picker("Between words", selection: choice) {
            ForEach(Self.presets, id: \.0) { Text($0.0).tag(Choice.fixed($0.1)) }
            Text("Custom").tag(Choice.custom)
        }
        if case .custom = choice.wrappedValue {
            LabeledContent("Custom separator") {
                TextField("e.g. ~", text: customText)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
    }

    private var choice: Binding<Choice> {
        Binding {
            Self.presets.contains { $0.1 == separator } ? .fixed(separator) : .custom
        } set: {
            switch $0 {
            case .fixed(let value): separator = value
            case .custom: separator = .text("~")
            }
        }
    }

    private var customText: Binding<String> {
        Binding {
            if case .text(let text) = separator { text } else { "" }
        } set: { separator = .text($0) }
    }
}
