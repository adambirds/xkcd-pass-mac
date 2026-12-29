import Foundation
import PassphraseKit
import StoreKitTest
import Testing
import UIKit
import XKCDPassCore

@testable import WordPass

@MainActor
@Suite(.serialized)
final class WordPassTests {
    let defaults: UserDefaults
    let suite = "tests-\(UUID().uuidString)"
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var service: String { suite }

    init() {
        defaults = UserDefaults(suiteName: suite)!
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
        Keychain.writeData(nil, service: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    func makeModel(pro: Bool = false) -> AppModel {
        AppModel(
            defaults: defaults, historyService: service, wordListFolder: folder, store: ProStore(debugPro: pro))
    }

    @Test func unsuitableWordsAreLeftOut() async throws {
        let all = Set(BuiltInWordList.allCases.flatMap(\.words))
        #expect(BuiltInWordList.unsuitable.subtracting(all) == [])
        for list in BuiltInWordList.allCases {
            #expect(BuiltInWordList.unsuitable.isDisjoint(with: list.suitableWords))
            #expect(Double(list.suitableWords.count) > Double(list.words.count) * 0.98)
        }
        let model = makeModel()
        model.options.minLength = PassphraseOptions.lengthRange.lowerBound
        model.options.maxLength = PassphraseOptions.lengthRange.upperBound
        #expect(model.wordCount == BuiltInWordList.effLong.suitableWords.count)
    }

    @Test func freeCopyHoldsFiveProfiles() async throws {
        let model = makeModel()
        #expect(model.profiles.count == 4)
        model.addProfile(named: " Work ")
        #expect(model.activeProfile?.name == "Work")
        model.addProfile(named: "Too many")
        #expect(model.profiles.count == 5)
        #expect(model.paywall == .profiles)
    }

    @Test func proHasUnlimitedProfiles() async throws {
        let model = makeModel(pro: true)
        for index in 0..<4 { model.addProfile(named: "P\(index)") }
        #expect(model.profiles.count == 8)
        #expect(model.paywall == nil)
    }

    @Test func profilesPersistAndTrackChanges() {
        let model = makeModel()
        model.applyProfile(model.profiles[1].id)
        #expect(model.wordSource == .builtIn(.effShort))
        #expect(!model.isProfileModified)
        model.options.wordCount = 9
        #expect(model.isProfileModified)
        let reopened = makeModel()
        #expect(reopened.activeProfileID == model.profiles[1].id)
        #expect(reopened.options.wordCount == 9)
        #expect(reopened.isProfileModified)
    }

    @Test func movingAndDeletingProfiles() {
        let model = makeModel()
        let names = model.profiles.map(\.name)
        model.moveProfiles(from: [0], to: 3)
        #expect(model.profiles.map(\.name) == [names[1], names[2], names[0], names[3]])
        model.moveProfiles(from: [2], to: 0)
        #expect(model.profiles.map(\.name) == names)
        model.deleteProfiles(at: [0])
        #expect(model.activeProfileID == nil)
        #expect(model.profiles.count == 3)
    }

    @Test func extraWordListsNeedPro() async throws {
        let free = makeModel()
        free.choose(.effShort)
        #expect(free.wordSource == .builtIn(.effShort))
        free.choose(.effSpecial)
        #expect(free.wordSource == .builtIn(.effShort))
        #expect(free.paywall == .wordLists)
    }

    @Test func importedListSurvivesRelaunch() async throws {
        let model = makeModel()
        let file = FileManager.default.temporaryDirectory.appending(path: "mine.txt")
        try "alpha\nbravo\ncharlie\n".write(to: file, atomically: true, encoding: .utf8)
        try model.importWordList(from: file)
        try FileManager.default.removeItem(at: file)
        #expect(model.customWordListName == "mine.txt")
        #expect(makeModel().wordCount == 3)
        #expect(makeModel().current != nil)
    }

    @Test func historyIsProOnlyAndPersists() async throws {
        let free = makeModel()
        free.copy(try #require(free.current))
        #expect(free.history.isEmpty)

        let pro = makeModel(pro: true)
        let phrase = try #require(pro.current)
        pro.copy(phrase)
        pro.copy(phrase)
        #expect(pro.history.map(\.text) == [phrase.text])
        #expect(makeModel().history.map(\.text) == [phrase.text])
        pro.keepHistory = false
        #expect(makeModel().history.isEmpty)
    }

    @Test func savingReadingReplacingAndDeleting() throws {
        let model = makeModel()
        let first = try #require(model.current)
        var request = KeychainSaveRequest()
        request.name = suite
        try model.save(first, request: request, replacing: false)
        let item = try #require(model.savedItems.first { $0.name == suite })
        defer { model.delete(item) }
        #expect(model.password(of: item) == first.text)

        model.regenerate()
        let second = try #require(model.current)
        #expect(throws: KeychainError.duplicate) { try model.save(second, request: request, replacing: false) }
        try model.save(second, request: request, replacing: true)
        #expect(model.password(of: item) == second.text)
        model.delete(item)
        #expect(!model.savedItems.contains { $0.name == suite })
    }

    @Test func clipboardExpiresAndStaysLocal() {
        let now = Date(timeIntervalSince1970: 1000)
        let normal = Clipboard.options(clearAfter: 60, shareWithDevices: false, now: now)
        #expect(normal[.expirationDate] as? Date == Date(timeIntervalSince1970: 1060))
        #expect(normal[.localOnly] as? Bool == true)
        let relaxed = Clipboard.options(clearAfter: 0, shareWithDevices: true, now: now)
        #expect(relaxed[.expirationDate] == nil)
        #expect(relaxed[.localOnly] as? Bool == false)
    }

    @Test func locksOnLaunchAndInBackground() {
        defaults.set(true, forKey: "requireUnlock")
        #expect(PrivacyGuard(defaults: defaults).isLocked)
        defaults.set(false, forKey: "requireUnlock")
        let open = PrivacyGuard(defaults: defaults)
        open.enteredBackground()
        #expect(!open.isLocked)
    }
}

/// Real purchases against Xcode's test store. Skipped where the simulator
/// can't reach it (iOS 26.5 under xcodebuild); run them from Xcode there.
@MainActor
@Suite(.serialized)
struct PurchaseTests {
    @Test func buyingUnlocksPro() async throws {
        let session = try SKTestSession(configurationFileNamed: "WordPass")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        // Without the test store, StoreKit finds the real product and buying
        // it waits at a sign-in prompt. Buying through the session fails.
        do {
            _ = try await session.buyProduct(identifier: ProStore.productID)
        } catch {
            try Test.cancel("The test store isn't available on this simulator")
        }
        session.clearTransactions()
        let store = ProStore()
        await store.refresh()
        #expect(!store.isPro)
        await store.loadProduct()
        #expect(store.product != nil)
        await store.buy()
        #expect(store.isPro)
        #expect(await ProStore.ownsPro())
    }
}
