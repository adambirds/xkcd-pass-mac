import PassphraseKit
import SwiftUI

/// The passphrase with each part coloured. Words alternate two tints, so
/// boundaries show even with no separator, and lines only break between
/// words.
struct PassphraseText: View {
    let passphrase: Passphrase
    var style: Font.TextStyle = .body
    @Environment(\.secretsHidden) private var hidden

    var body: some View {
        if hidden {
            HiddenSecret()
        } else {
            FlowLayout {
                ForEach(Array(chunks.enumerated()), id: \.offset) { _, chunk in
                    Text(chunk)
                        .font(.system(style, design: .monospaced, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(passphrase.text)
        }
    }

    /// Each word with whatever follows it.
    private var chunks: [AttributedString] {
        var result: [AttributedString] = []
        var wordIndex = 0
        for part in passphrase.parts {
            var piece = AttributedString(part.text)
            switch part.kind {
            case .word:
                piece.foregroundColor = wordIndex.isMultiple(of: 2) ? .primary : .accentColor
                wordIndex += 1
            case .separator: piece.foregroundColor = .secondary
            case .digits: piece.foregroundColor = .orange
            case .symbol: piece.foregroundColor = .pink
            }
            if part.kind == .word || result.isEmpty {
                result.append(piece)
            } else {
                result[result.count - 1] += piece
            }
        }
        return result
    }
}

struct HiddenSecret: View {
    var body: some View {
        Label("Hidden while the screen is shared", systemImage: "eye.slash")
            .font(.callout)
            .foregroundStyle(.secondary)
    }
}

/// Places views in rows, wrapping to the next row when one is full.
struct FlowLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(subviews, width: bounds.width).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x)
        }
        return (CGSize(width: widest, height: y + rowHeight), frames)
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
