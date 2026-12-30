import Foundation

/// A place the user can travel from or to.
struct Place: Hashable, Codable {
    var name: String
    var subtitle = ""
    var lat: Double
    var lon: Double
}

/// One trip option shown in results, from the backend or built from MapKit legs.
struct Route: Identifiable, Hashable {
    let id = UUID()
    var legs: [Leg]
    var transfers: Int
    /// Driving distance for the whole trip, used to compare against driving alone.
    var directMeters: Double?

    var departure: Date {
        legs.first?.startTime ?? .distantPast
    }

    var arrival: Date {
        legs.last?.endTime ?? .distantPast
    }

    var duration: TimeInterval {
        max(0, arrival.timeIntervalSince(departure))
    }

    var walkingSeconds: TimeInterval {
        legs.filter { $0.mode == .walk }.reduce(0) { $0 + $1.duration }
    }

    var isCancelled: Bool {
        legs.contains(where: \.isCancelled)
    }

    var co2: CO2Estimate {
        Emissions.estimate(for: legs)
    }

    var price: PriceEstimate {
        PriceEstimate.forLegs(legs)
    }

    var usesRideshare: Bool {
        legs.contains { $0.mode == .car }
    }

    var usesTransit: Bool {
        legs.contains(where: \.mode.isTransit)
    }

    static func transferCount(_ legs: [Leg]) -> Int {
        max(0, legs.filter { $0.mode != .walk }.count - 1)
    }
}

extension Leg {
    var isCancelled: Bool {
        cancelled || from.cancelled || to.cancelled
    }
}

extension LegMode {
    var isTransit: Bool {
        [.bus, .subway, .train, .intercity, .tram, .ferry].contains(self)
    }
}
