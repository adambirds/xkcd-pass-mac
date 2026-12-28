import Observation
import StoreKit

/// What WordPass Pro unlocks. Security features are always free.
enum ProFeature: String, CaseIterable, Identifiable {
    case profiles, history, wordLists, shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .profiles: "Unlimited profiles"
        case .history: "Passphrase history"
        case .wordLists: "More word lists"
        case .shortcuts: "Widgets and Shortcuts"
        }
    }

    var detail: String {
        switch self {
        case .profiles: "Keep a set of options for every kind of site."
        case .history: "Find any passphrase you copied or saved, encrypted on this device."
        case .wordLists: "Use the EFF special list or import your own."
        case .shortcuts: "Make and copy a passphrase from your Home Screen, Lock Screen or Siri."
        }
    }

    var symbol: String {
        switch self {
        case .profiles: "slider.horizontal.3"
        case .history: "clock.arrow.circlepath"
        case .wordLists: "text.book.closed"
        case .shortcuts: "square.stack.3d.up"
        }
    }
}

/// The one-off WordPass Pro purchase, straight from the App Store.
@MainActor
@Observable
final class ProStore {
    nonisolated static let productID = "uk.co.adbsoftwaresolutions.wordpassGenerator.pro"

    private(set) var isPro = false
    /// False until the App Store has said whether Pro is owned.
    private(set) var isLoaded = false
    private(set) var product: Product?
    private(set) var isBusy = false
    var message: String?

    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        #if DEBUG
        // For tests of Pro features without a purchase.
        if CommandLine.arguments.contains("-debugPro") {
            isDebugPro = true
            isPro = true
            isLoaded = true
            return
        }
        #endif
        updates = Task { [weak self] in
            await self?.refresh()
            // Purchases from other devices, Ask to Buy approvals and refunds.
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
    }

    #if DEBUG
    @ObservationIgnored private var isDebugPro = false

    init(debugPro: Bool) {
        isDebugPro = debugPro
        isPro = debugPro
        isLoaded = true
    }
    #endif

    deinit { updates?.cancel() }

    /// Whether this Apple Account owns Pro. Works offline.
    nonisolated static func ownsPro() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == productID,
                transaction.revocationDate == nil
            {
                return true
            }
        }
        return false
    }

    func refresh() async {
        #if DEBUG
        if isDebugPro { return }
        #endif
        isPro = await Self.ownsPro()
        isLoaded = true
    }

    func loadProduct() async {
        guard product == nil else { return }
        message = nil
        product = try? await Product.products(for: [Self.productID]).first
        if product == nil { message = "The App Store isn't available right now. Try again later." }
    }

    func buy() async {
        guard let product, !isBusy else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
            case .success(.unverified):
                message = "The App Store couldn't verify the purchase."
            case .pending:
                message = "Your purchase is waiting for approval. Pro unlocks once it's approved."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        guard !isBusy else { return }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            try await AppStore.sync()
            await refresh()
            if !isPro { message = "No WordPass Pro purchase was found for this Apple Account." }
        } catch StoreKitError.userCancelled {
            return
        } catch {
            message = error.localizedDescription
        }
    }
}
