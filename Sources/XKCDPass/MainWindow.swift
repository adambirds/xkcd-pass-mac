import XKCDPassCore
import PassphraseKit
import SwiftUI
import UniformTypeIdentifiers

enum Screen: String, CaseIterable, Identifiable {
    case generate, history, keychain

    var id: String { rawValue }

    var title: String {
        switch self {
        case .generate: "Generate"
        case .history: "History"
        case .keychain: "Saved in Keychain"
        }
    }

    var symbol: String {
        switch self {
        case .generate: "wand.and.stars"
        case .history: "clock.arrow.circlepath"
        case .keychain: "key"
        }
    }
}

struct MainWindow: View {
    static let id = "main"
    @Bindable var model: AppModel
    let streamer: StreamerMode

    var body: some View {
        VStack(spacing: 0) {
            StreamerBanner(streamer: streamer)
            content
        }
        .environment(\.secretsHidden, streamer.isActive)
        .animation(.easeOut(duration: 0.2), value: streamer.isActive)
    }

    private var content: some View {
        NavigationSplitView {
            List(Screen.allCases, selection: $model.screen) { screen in
                Label(screen.title, systemImage: screen.symbol)
                    .badge(badge(for: screen))
                    .tag(screen)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            switch model.screen ?? .generate {
            case .generate:
                HSplitView {
                    GeneratorPane(model: model)
                        .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                    OptionsPane(model: model)
                        .frame(minWidth: 300, idealWidth: 320, maxWidth: 380, maxHeight: .infinity)
                }
                .navigationTitle(AppFlavour.name)
            case .history:
                HistoryView(model: model)
            case .keychain:
                KeychainView(model: model)
            }
        }
        .sheet(item: $model.pendingSave) { passphrase in
            SaveToKeychainSheet(model: model, passphrase: passphrase)
        }
    }

    private func badge(for screen: Screen) -> Int {
        switch screen {
        case .generate: 0
        case .history: model.history.count
        case .keychain: model.keychainItems.count
        }
    }
}

// MARK: - Generator

private struct GeneratorPane: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PassphraseCard(model: model)
                if let entropy = model.entropy {
                    StrengthView(
                        entropy: entropy, wordCount: model.wordCount, options: model.options,
                        length: model.current?.text.count ?? 0)
                }
                if !model.alternatives.isEmpty {
                    AlternativesList(model: model)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.background)
    }
}

private struct PassphraseCard: View {
    @Bindable var model: AppModel
    @State private var showCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Group {
                if let current = model.current {
                    PassphraseText(passphrase: current, size: 30)
                        .textSelection(.enabled)
                        .id(current.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    Label(model.problem ?? "No passphrase", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.title3)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
            .animation(.easeOut(duration: 0.15), value: model.current?.id)

            HStack(spacing: 10) {
                Button {
                    model.regenerate()
                } label: {
                    Label("Generate", systemImage: "arrow.clockwise")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.space, modifiers: [])

                Button {
                    model.copyCurrent()
                } label: {
                    Label(showCopied ? "Copied" : "Copy", systemImage: showCopied ? "checkmark" : "doc.on.doc")
                        .frame(minWidth: 90)
                }
                .controlSize(.large)
                .disabled(model.current == nil)
                .keyboardShortcut(.return, modifiers: [.command])

                Button {
                    model.pendingSave = model.current
                } label: {
                    Label("Save…", systemImage: "key")
                }
                .controlSize(.large)
                .disabled(model.current == nil)
                .help("Save to Keychain (⌘S)")

                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
        .onChange(of: model.copyTick) {
            showCopied = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                showCopied = false
            }
        }
    }
}

/// The passphrase with each part coloured: words alternate two tints, so
/// word boundaries show even with no separator.
struct PassphraseText: View {
    let passphrase: Passphrase
    var size: CGFloat = 17
    @Environment(\.secretsHidden) private var hidden

    var body: some View {
        if hidden {
            HiddenSecret(size: max(12, size * 0.6))
        } else {
            text
        }
    }

    private var text: some View {
        // One line, shrinking to fit: wrapping would split words mid-way.
        Text(attributed)
            .font(.system(size: size, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .minimumScaleFactor(0.35)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        var wordIndex = 0
        for part in passphrase.parts {
            var piece = AttributedString(part.text)
            switch part.kind {
            case .word:
                piece.foregroundColor = wordIndex.isMultiple(of: 2) ? Color.primary : Color.accentColor
                wordIndex += 1
            case .separator:
                piece.foregroundColor = .secondary
            case .digits:
                piece.foregroundColor = .orange
            case .symbol:
                piece.foregroundColor = .pink
            }
            result += piece
        }
        return result
    }
}

private struct StrengthView: View {
    let entropy: Entropy
    let wordCount: Int
    let options: PassphraseOptions
    let length: Int
    @Environment(\.secretsHidden) private var hidden

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(entropy.strength.title)
                    .font(.headline)
                    .foregroundStyle(entropy.strength.colour)
                Text("\(Int(entropy.bits.rounded())) bits of entropy")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
                Text(hidden ? "\(wordCount.formatted()) words to pick from" : "\(length) characters · \(wordCount.formatted()) words to pick from")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(entropy.strength.colour.gradient)
                        .frame(width: max(8, geo.size.width * entropy.meterFraction))
                }
            }
            .frame(height: 8)
            .animation(.easeOut(duration: 0.25), value: entropy.bits)
            Text("About **\(entropy.crackTimeDescription)** on average to crack offline at 10 billion guesses a second, even for an attacker who knows these exact settings.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if entropy.strength < .good {
                Label(advice, systemImage: "lightbulb")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
        }
    }

    private var advice: String {
        options.wordCount < 6 ? "Add a word or two: each EFF long word adds about 13 bits." : "Use a longer word list or add digits."
    }
}

extension Entropy.Strength {
    var colour: Color {
        switch self {
        case .weak: .red
        case .fair: .orange
        case .good: .yellow
        case .strong: .green
        case .excellent: .mint
        }
    }
}

private struct AlternativesList: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("More suggestions")
                .font(.headline)
            VStack(spacing: 0) {
                ForEach(model.alternatives) { phrase in
                    PassphraseRow(passphrase: phrase, copy: { model.copy(phrase) }) {
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) { model.promote(phrase) }
                        } label: {
                            Image(systemName: "arrow.up.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Use this one")
                        Button {
                            model.pendingSave = phrase
                        } label: {
                            Image(systemName: "key")
                        }
                        .buttonStyle(.borderless)
                        .help("Save to Keychain…")
                    }
                    if phrase != model.alternatives.last { Divider() }
                }
            }
            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct PassphraseRow<Accessory: View>: View {
    let passphrase: Passphrase
    let copy: () -> Void
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack(spacing: 10) {
            PassphraseText(passphrase: passphrase)
                .textSelection(.enabled)
            Spacer(minLength: 8)
            accessory()
            Button(action: copy) {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Copy")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Options

private struct OptionsPane: View {
    @Bindable var model: AppModel
    @State private var importing = false

    var body: some View {
        Form {
            ProfileSection(model: model)

            Section("Words") {
                Stepper(value: $model.options.wordCount, in: PassphraseOptions.wordCountRange) {
                    LabeledContent("Number of words", value: "\(model.options.wordCount)")
                }
                Picker("Word list", selection: wordListSelection) {
                    ForEach(BuiltInWordList.allCases) { list in
                        Text(list.title).tag(WordListChoice.builtIn(list))
                    }
                    if let name = model.customWordListName {
                        Divider()
                        Text(name).tag(WordListChoice.custom)
                    }
                    Divider()
                    Text("Choose a File…").tag(WordListChoice.choose)
                }
                if case .builtIn(let list) = model.wordSource {
                    Text(list.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Stepper(value: minLength, in: PassphraseOptions.lengthRange) {
                    LabeledContent("Shortest word", value: "\(model.options.minLength) letters")
                }
                Stepper(value: maxLength, in: PassphraseOptions.lengthRange) {
                    LabeledContent("Longest word", value: "\(model.options.maxLength) letters")
                }
                TextField("Allowed characters", text: $model.options.validCharacters, prompt: Text("any"))
                    .help("A regular expression for one character, like [a-z] to skip words with hyphens. Leave empty to allow any.")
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

            Section("Suggestions") {
                Stepper(value: $model.alternativeCount, in: 0...10) {
                    LabeledContent("Extra suggestions", value: "\(model.alternativeCount)")
                }
            }

            Section {
                Button("Reset to Defaults") { model.resetOptions() }
                    .disabled(model.options == PassphraseOptions() && model.wordSource == .builtIn(.effLong))
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .text]) { result in
            if case .success(let url) = result {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                model.useCustomWordList(at: url)
            }
        }
    }

    private enum WordListChoice: Hashable {
        case builtIn(BuiltInWordList)
        case custom
        case choose
    }

    private var wordListSelection: Binding<WordListChoice> {
        Binding {
            switch model.wordSource {
            case .builtIn(let list): .builtIn(list)
            case .custom: .custom
            }
        } set: { choice in
            switch choice {
            case .builtIn(let list): model.wordSource = .builtIn(list)
            case .custom: break
            case .choose: importing = true
            }
        }
    }

    // Moving one end of the range past the other drags the other along.
    private var minLength: Binding<Int> {
        Binding { model.options.minLength } set: { value in
            model.options.minLength = value
            if model.options.maxLength < value { model.options.maxLength = value }
        }
    }

    private var maxLength: Binding<Int> {
        Binding { model.options.maxLength } set: { value in
            model.options.maxLength = value
            if model.options.minLength > value { model.options.minLength = value }
        }
    }
}

private struct SeparatorPicker: View {
    @Binding var separator: Separator
    @State private var customText = ""

    private enum Choice: Hashable {
        case none, hyphen, underscore, period, space, custom, randomSymbol, randomDigit
    }

    var body: some View {
        Picker("Between words", selection: choice) {
            Text("Nothing").tag(Choice.none)
            Text("Hyphen  -").tag(Choice.hyphen)
            Text("Underscore  _").tag(Choice.underscore)
            Text("Full stop  .").tag(Choice.period)
            Text("Space").tag(Choice.space)
            Text("Custom…").tag(Choice.custom)
            Divider()
            Text("Random symbol").tag(Choice.randomSymbol)
            Text("Random digit").tag(Choice.randomDigit)
        }
        if choice.wrappedValue == .custom {
            TextField("Separator", text: $customText, prompt: Text("e.g. ~"))
                .onChange(of: customText) { _, text in separator = .text(text) }
        }
    }

    init(separator: Binding<Separator>) {
        _separator = separator
        if case .text(let text) = separator.wrappedValue { _customText = State(initialValue: text) }
    }

    private var choice: Binding<Choice> {
        Binding {
            switch separator {
            case .none: .none
            case .hyphen: .hyphen
            case .underscore: .underscore
            case .period: .period
            case .space: .space
            case .text: .custom
            case .randomSymbol: .randomSymbol
            case .randomDigit: .randomDigit
            }
        } set: { choice in
            switch choice {
            case .none: separator = .none
            case .hyphen: separator = .hyphen
            case .underscore: separator = .underscore
            case .period: separator = .period
            case .space: separator = .space
            case .custom:
                if customText.isEmpty { customText = "~" }
                separator = .text(customText)
            case .randomSymbol: separator = .randomSymbol
            case .randomDigit: separator = .randomDigit
            }
        }
    }
}
