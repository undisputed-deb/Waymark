import SwiftUI

/// The trip drawn as legs whose widths follow their duration.
struct Ribbon: View {
    let legs: [Leg]
    @ScaledMetric private var height = 28.0

    var body: some View {
        RibbonLayout(weights: legs.map(\.duration)) {
            ForEach(Array(legs.enumerated()), id: \.offset) { _, leg in
                segment(leg)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func segment(_ leg: Leg) -> some View {
        if leg.mode == .walk {
            VStack(spacing: 2) {
                Image(systemName: leg.symbol).font(.caption)
                Line().stroke(style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 7]))
                    .frame(height: 4)
                    .padding(.horizontal, 3)
            }
            .foregroundStyle(Theme.mode(.walk))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    Image(systemName: leg.symbol)
                    Text(leg.lineName ?? leg.title).lineLimit(1).fixedSize()
                }
                .padding(.horizontal, 6)
                Image(systemName: leg.symbol)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.onMode)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.mode(leg.mode), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// Gives every leg a minimum width, then shares the rest by duration.
private struct RibbonLayout: Layout {
    let weights: [Double]
    private let gap = 2.0
    private let minimum = 30.0

    func sizeThatFits(proposal: ProposedViewSize, subviews _: Subviews, cache _: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 300, height: 28))
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        guard !subviews.isEmpty else { return }
        let count = Double(subviews.count)
        let available = max(0, bounds.width - gap * (count - 1))
        let floor = min(minimum, available / count)
        let spare = available - floor * count
        let total = max(weights.reduce(0, +), 1)
        var x = bounds.minX
        for (view, weight) in zip(subviews, weights) {
            let width = floor + spare * weight / total
            view.place(
                at: CGPoint(x: x, y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
            x += width + gap
        }
    }
}
