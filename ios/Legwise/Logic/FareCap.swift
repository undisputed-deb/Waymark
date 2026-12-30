import Foundation

/// OMNY's weekly cap for subway and local bus: 12 paid rides ($35) in a rolling 7 days, then rides are free.
enum FareCap {
    static let paidRides = 12
    static let amount = 35.0
    static let window: TimeInterval = 7 * 24 * 60 * 60

    /// Express buses have their own fare and cap, so only local-fare trips count.
    static func counts(_ route: Route) -> Bool {
        NYCFare.total(route.legs.filter { ![.walk, .bike, .car].contains($0.mode) }) == NYCFare.local
    }

    static func ridesTaken(_ dates: [Date], now: Date = .now) -> Int {
        dates.filter { $0 <= now && now.timeIntervalSince($0) < window }.count
    }

    static func ridesLeft(_ dates: [Date], now: Date = .now) -> Int {
        max(0, paidRides - ridesTaken(dates, now: now))
    }
}
