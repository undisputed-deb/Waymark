import Foundation

/// A price range in US dollars. `missingFare` means a transit fare is unknown and not included.
struct PriceEstimate: Hashable {
    var low: Double
    var high: Double
    var missingFare: Bool

    var midpoint: Double {
        (low + high) / 2
    }

    static func forLegs(_ legs: [Leg]) -> PriceEstimate {
        var total = PriceEstimate(low: 0, high: 0, missingFare: false)
        for leg in legs where leg.mode == .car {
            let ride = RideEstimate.range(meters: leg.distanceMeters, seconds: leg.duration)
            total.low += ride.low
            total.high += ride.high
        }
        let paid = legs.filter { ![.walk, .bike, .car].contains($0.mode) }
        if let fare = NYCFare.total(paid) {
            total.low += fare
            total.high += fare
        }
        total.missingFare = paid.contains { !NYCFare.covers($0) }
        return total
    }
}

/// Rough rideshare range, not a quote. Uber and Lyft give no price we may use.
enum RideEstimate {
    /// Midpoints of third-party NYC figures ($1.69-1.81/mi, $0.33-0.35/min).
    static let perMile = 1.75
    static let perMinute = 0.34
    /// Our own assumption, NOT sourced: base fare plus booking fee.
    static let baseAndFees = 4.0
    /// Wide band on purpose.
    static let spread = 0.35

    static func range(meters: Double, seconds: TimeInterval) -> PriceEstimate {
        let minutes = seconds.isFinite ? max(0, seconds) / 60 : 0
        let mid = baseAndFees + perMile * Emissions.miles(meters) + perMinute * minutes
        return PriceEstimate(
            low: (mid * (1 - spread)).rounded(),
            high: (mid * (1 + spread)).rounded(),
            missingFare: false
        )
    }
}

/// MTA published fares from January 2026 (mta.info). Other cities and railroads: no table yet.
enum NYCFare {
    static let local = 3.00
    static let express = 7.25

    static func covers(_ leg: Leg) -> Bool {
        guard leg.mode == .subway || leg.mode == .bus, let agency = leg.agency else { return false }
        return agency.contains("New York City Transit") || agency.contains("MTA Bus")
    }

    // ponytail: ignores the 2 hour transfer window, the weekly cap and reduced fares.
    /// One fare per trip, since OMNY transfers between subway and bus are free.
    static func total(_ legs: [Leg]) -> Double? {
        let covered = legs.filter(covers)
        guard !covered.isEmpty else { return nil }
        let isExpress = covered.contains { leg in
            guard leg.mode == .bus, let line = leg.lineName else { return false }
            return ["X", "SIM", "BM", "QM", "BxM"].contains { line.hasPrefix($0) }
        }
        return isExpress ? express : local
    }
}
