import SwiftUI

struct RouteRow: View {
    let route: Route
    let tags: [String]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if route.isCancelled {
                Label("Cancelled", systemImage: "xmark.octagon")
                    .font(.headline)
                    .foregroundStyle(Theme.warn)
            }
            header
            if typeSize.isAccessibilitySize {
                ForEach(Array(route.legs.enumerated()), id: \.offset) { _, leg in
                    Label("\(leg.title), \(Format.minutes(leg.duration))", systemImage: leg.symbol)
                }
            } else {
                Ribbon(legs: route.legs)
            }
            details
            if !tags.isEmpty {
                Text(tags.joined(separator: " · "))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.eco)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Format.spoken(route) + " " + tags.joined(separator: ", "))
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return layout {
            Text(Format.time(route.arrival))
                .font(.title.weight(.bold))
                .fontDesign(.rounded)
                .monospacedDigit()
            Text("\(Format.minutes(route.duration)) · leave \(Format.time(route.departure))")
                .font(.subheadline)
                .foregroundStyle(Theme.ink2)
        }
    }

    @ViewBuilder private var details: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(Format.price(route.price))
                .font(.headline)
                .monospacedDigit()
            if !typeSize.isAccessibilitySize { Spacer() }
            Text(Format.co2(route.co2))
                .font(.subheadline)
                .foregroundStyle(Theme.ink2)
        }
        if let leg = route.legs.first(where: \.mode.isTransit) {
            layout {
                Text("\(leg.title) at \(Format.time(leg.startTime))")
                    .font(.subheadline)
                    .foregroundStyle(leg.isCancelled ? Theme.warn : Theme.ink2)
                DepartureBadge(realtime: leg.realtime)
            }
        }
    }
}
