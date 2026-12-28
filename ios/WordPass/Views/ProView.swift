import SwiftUI

struct ProView: View {
    let store: ProStore
    let feature: ProFeature
    @Environment(\.dismiss) private var dismiss

    /// The feature they tapped comes first.
    private var features: [ProFeature] { [feature] + ProFeature.allCases.filter { $0 != feature } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 8) {
                        Image(systemName: "key.fill").font(.system(size: 44)).foregroundStyle(.tint)
                        Text("WordPass Pro").font(.largeTitle.bold())
                        Text("Pay once. No subscription, no ads.").foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(features) { item in
                            HStack(alignment: .top, spacing: 16) {
                                Image(systemName: item.symbol).font(.title2).foregroundStyle(.tint).frame(width: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.headline)
                                    Text(item.detail).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) { purchase }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .task { await store.loadProduct() }
        .onChange(of: store.isPro) { _, isPro in if isPro { dismiss() } }
    }

    private var purchase: some View {
        VStack(spacing: 12) {
            if let message = store.message {
                Text(message).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if let product = store.product {
                Button {
                    Task { await store.buy() }
                } label: {
                    Text("Unlock for \(product.displayPrice)").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("buy")
            } else if store.message == nil {
                ProgressView()
            } else {
                Button("Try Again") { Task { await store.loadProduct() } }.buttonStyle(.bordered)
            }
            Button("Restore Purchase") { Task { await store.restore() } }.font(.footnote)
        }
        .controlSize(.large)
        .disabled(store.isBusy)
        .padding()
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}
