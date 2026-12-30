import Foundation

/// The best transit, ride and mixed option side by side, with one plain sentence comparing two of them.
struct TradeOff: Equatable {
    enum Kind: String, CaseIterable {
        case transit = "Transit"
        case ride = "Ride"
        case mix = "Ride + transit"

        func matches(_ route: Route) -> Bool {
            switch self {
            case .transit: route.usesTransit && !route.usesRideshare
            case .ride: route.usesRideshare && !route.usesTransit
            case .mix: route.usesRideshare && route.usesTransit
            }
        }
    }

    struct Option: Equatable, Identifiable {
        var kind: Kind
        var route: Route

        var id: Kind {
            kind
        }
    }

    var options: [Option]
    var sentence: String

    /// nil when there is nothing to trade off (fewer than two kinds of route).
    init?(routes: [Route]) {
        let usable = routes.filter { !$0.isCancelled }
        // "Best" is whichever gets you there first.
        options = Kind.allCases.compactMap { kind in
            usable.filter(kind.matches).min { $0.arrival < $1.arrival }.map { Option(kind: kind, route: $0) }
        }
        guard options.count >= 2 else { return nil }
        // Ride against transit when both exist, because that is the question people ask.
        let first = options.first { $0.kind == .ride } ?? options[options.count - 1]
        let second = options.first { $0.kind == .transit } ?? options[0]
        sentence = Self.compare(first, with: second)
    }

    static func compare(_ first: Option, with second: Option) -> String {
        let sooner = Int((second.route.arrival.timeIntervalSince(first.route.arrival) / 60).rounded())
        let price = first.route.price
        let other = second.route.price
        let name = first.kind.rawValue
        if price.missingFare || other.missingFare {
            let time = sooner == 0 ? "\(name) arrives at about the same time"
                : "\(name) gets you there \(abs(sooner)) min \(sooner > 0 ? "sooner" : "later")"
            return "\(time). A transit fare is unknown, so we can't compare cost."
        }
        let extra = Int((price.midpoint - other.midpoint).rounded())
        let dollars = Format.dollars(Double(abs(extra)))
        let cost = extra == 0 ? "about the same price" : "about \(dollars) \(extra > 0 ? "more" : "cheaper")"
        if sooner == 0 {
            return "About the same arrival time. \(name) is \(cost)."
        }
        if sooner > 0 {
            return extra > 0
                ? "\(name) saves \(sooner) min for \(cost)."
                : "\(name) saves \(sooner) min and is \(cost)."
        }
        // The first option is later. Lead with whichever side wins on time.
        if extra > 0 {
            return "\(second.kind.rawValue) is \(-sooner) min sooner and about \(dollars) cheaper."
        }
        return "\(name) is \(cost) but arrives \(-sooner) min later."
    }
}
