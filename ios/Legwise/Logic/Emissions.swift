import Foundation

struct CO2Estimate: Hashable {
    var kg: Double
    /// True when a leg has no sourced factor, so `kg` is only a partial total.
    var hasUnknown: Bool
}

/// Factors: EPA GHG Emission Factors Hub 2025, Table 10. kg CO2 per mile.
enum Emissions {
    static let carPerVehicleMile = 0.297
    static let transitRailPerPassengerMile = 0.093
    static let commuterRailPerPassengerMile = 0.133
    static let intercityRailPerPassengerMile = 0.096
    static let busPerPassengerMile = 0.066
    /// UCS 2020: share of ride-hail miles with no passenger.
    static let rideshareEmptyShare = 0.42
    /// Our own derivation, not an EPA figure.
    static let ridesharePerTripMile = carPerVehicleMile / (1 - rideshareEmptyShare)

    static let metersPerMile = 1609.344

    static let sourceURL = "https://www.epa.gov/system/files/documents/2025-01/ghg-emission-factors-hub-2025.pdf"
    static let rideshareSourceURL = "https://www.ucs.org/resources/ride-hailing-problem-climate"

    /// nil means we have no sourced figure.
    static func kgPerMile(_ mode: LegMode) -> Double? {
        switch mode {
        case .walk, .bike: 0
        case .car: ridesharePerTripMile
        case .subway, .tram: transitRailPerPassengerMile
        case .train: commuterRailPerPassengerMile
        case .intercity: intercityRailPerPassengerMile
        case .bus: busPerPassengerMile
        case .bikeshare, .scooter, .ferry, .other: nil
        }
    }

    static func miles(_ meters: Double) -> Double {
        meters.isFinite ? max(0, meters) / metersPerMile : 0
    }

    static func estimate(for legs: [Leg]) -> CO2Estimate {
        legs.reduce(into: CO2Estimate(kg: 0, hasUnknown: false)) { total, leg in
            if let factor = kgPerMile(leg.mode) {
                total.kg += factor * miles(leg.distanceMeters)
            } else {
                total.hasUnknown = true
            }
        }
    }

    static func drivingAloneKg(meters: Double) -> Double {
        carPerVehicleMile * miles(meters)
    }

    /// Whole percent saved compared with driving alone; nil if not comparable or not a saving.
    static func percentLessThanDriving(_ co2: CO2Estimate, meters: Double?) -> Int? {
        guard let meters, !co2.hasUnknown else { return nil }
        let drive = drivingAloneKg(meters: meters)
        guard drive > 0, co2.kg < drive else { return nil }
        return Int(((1 - co2.kg / drive) * 100).rounded())
    }
}
