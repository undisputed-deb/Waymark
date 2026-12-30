import Foundation

enum Format {
    static func minutes(_ seconds: TimeInterval) -> String {
        let total = max(1, Int((seconds / 60).rounded()))
        return total < 60 ? "\(total) min" : "\(total / 60) h \(total % 60) min"
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    static func dollars(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    static func price(_ price: PriceEstimate) -> String {
        if price.high == 0 { return price.missingFare ? "Fare not available" : "Free" }
        if price.low == price.high {
            let fare = price.low.formatted(.currency(code: "USD"))
            return price.missingFare ? fare + " + fare" : fare
        }
        let range = "Est. \(dollars(price.low))–\(price.high.formatted(.number.precision(.fractionLength(0))))"
        return price.missingFare ? range + " + fare" : range
    }

    static func co2(_ co2: CO2Estimate) -> String {
        if co2.hasUnknown, co2.kg == 0 { return "CO2 not available" }
        let value = co2.kg.formatted(.number.precision(.fractionLength(1)))
        return "\(value) kg CO2" + (co2.hasUnknown ? " + unknown" : "")
    }

    static func distance(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }

    /// One VoiceOver sentence for a result row.
    static func spoken(_ route: Route) -> String {
        let steps = route.legs.map { leg in
            leg.mode == .walk ? "walk \(minutes(leg.duration))" : leg.title
        }.joined(separator: ", then ")
        let price = price(route.price)
            .replacingOccurrences(of: "Est. ", with: "estimated ")
            .replacingOccurrences(of: "–", with: " to ")
        let co2 = co2(route.co2).replacingOccurrences(of: "kg CO2", with: "kilograms of carbon dioxide")
        let cancelled = route.isCancelled ? "Cancelled. " : ""
        let transit = route.legs.first(where: \.mode.isTransit).map {
            " \($0.title) departs \(time($0.startTime)), \($0.realtime ? "live" : "scheduled")."
        } ?? ""
        return cancelled + "Leave \(time(route.departure)), arrive \(time(route.arrival)), "
            + "\(minutes(route.duration)).\(transit) \(steps). \(price). \(co2)."
    }
}

extension Leg {
    var title: String {
        let name = lineName.map { " \($0)" } ?? ""
        return switch mode {
        case .walk: "Walk"
        case .car: "Ride"
        case .bike: "Bike"
        case .bikeshare: "Bike share"
        case .scooter: "Scooter"
        case .bus: "Bus\(name)"
        case .subway: "Subway\(name)"
        case .train: "Train\(name)"
        case .intercity: "Intercity train\(name)"
        case .tram: "Tram\(name)"
        case .ferry: "Ferry\(name)"
        case .other: "Transit\(name)"
        }
    }

    var symbol: String {
        mode.symbol
    }
}

extension LegMode {
    var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .car: "car.fill"
        case .subway: "tram.fill.tunnel"
        case .bus: "bus.fill"
        case .train, .intercity: "train.side.front.car"
        case .tram: "tram.fill"
        case .bike, .bikeshare: "bicycle"
        case .scooter: "scooter"
        case .ferry: "ferry.fill"
        case .other: "arrow.triangle.swap"
        }
    }

    var label: String {
        switch self {
        case .car: "Rideshare"
        case .bikeshare: "Bike share"
        case .intercity: "Intercity rail"
        default: rawValue.capitalized
        }
    }
}
