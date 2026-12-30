import SwiftUI

/// Sits on top of the results: the sentence first, then one tappable row per way of travelling.
struct TradeOffSection: View {
    let tradeOff: TradeOff
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Section("The trade-off") {
            Text(tradeOff.sentence)
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .accessibilityIdentifier("tradeoff-sentence")
            ForEach(tradeOff.options) { option in
                NavigationLink(value: option.route) { row(option) }
                    .accessibilityIdentifier("tradeoff-\(option.kind)")
            }
        }
        .listRowBackground(Theme.surface)
    }

    private func row(_ option: TradeOff.Option) -> some View {
        let route = option.route
        let longest = tradeOff.options.map(\.route.duration).max() ?? 1
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return VStack(alignment: .leading, spacing: 4) {
            layout {
                Text(option.kind.rawValue).font(.subheadline.weight(.semibold))
                if !typeSize.isAccessibilitySize { Spacer() }
                Text("\(Format.minutes(route.duration)), arrive \(Format.time(route.arrival))")
                    .font(.subheadline)
                    .monospacedDigit()
            }
            // Bar length compares door-to-door time at a glance.
            Capsule()
                .fill(color(option.kind))
                .frame(height: 6)
                .scaleEffect(x: longest > 0 ? max(0.03, route.duration / longest) : 1, anchor: .leading)
                .accessibilityHidden(true)
            layout {
                Text(Format.price(route.price))
                if !typeSize.isAccessibilitySize { Spacer() }
                Text(Format.co2(route.co2))
            }
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(Theme.ink2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Best \(option.kind.rawValue). " + Format.spoken(route))
    }

    private func color(_ kind: TradeOff.Kind) -> Color {
        switch kind {
        case .transit: Theme.mode(.subway)
        case .ride: Theme.mode(.car)
        case .mix: Theme.mode(.train)
        }
    }
}
