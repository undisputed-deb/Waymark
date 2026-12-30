import CoreLocation
import Foundation

/// Builds ride + transit mixes by swapping a long first or last walk for a ride.
enum RouteBuilder {
    static let longWalk: TimeInterval = 8 * 60
    /// Time allowed for the ride to show up, or to reach the platform.
    static let pickupBuffer: TimeInterval = 3 * 60

    static func longWalks(in itinerary: Itinerary) -> (first: Leg?, last: Leg?) {
        guard itinerary.legs.contains(where: \.mode.isTransit) else { return (nil, nil) }
        func isLong(_ leg: Leg?) -> Leg? {
            guard let leg, leg.mode == .walk, leg.duration >= longWalk else { return nil }
            return leg
        }
        return (isLong(itinerary.legs.first), isLong(itinerary.legs.last))
    }

    /// `firstRide` / `lastRide` are drive legs covering the same ground; times are re-anchored to the transit legs.
    static func mixed(_ itinerary: Itinerary, firstRide: Leg?, lastRide: Leg?, now: Date = .now) -> Route? {
        var legs = itinerary.legs
        var swapped = false
        // A ride plus the wait for it has to beat the walk.
        func isFaster(_ ride: Leg, than walk: Leg) -> Bool {
            ride.duration + pickupBuffer < walk.duration
        }
        if var ride = firstRide, let walk = legs.first, isFaster(ride, than: walk) {
            let end = walk.endTime.addingTimeInterval(-pickupBuffer)
            ride.startTime = end.addingTimeInterval(-ride.duration)
            ride.endTime = end
            // Too late to catch it: the ride would have to be ordered in the past.
            if ride.startTime >= now.addingTimeInterval(pickupBuffer) {
                legs[0] = ride
                swapped = true
            }
        }
        if var ride = lastRide, let walk = legs.last, isFaster(ride, than: walk) {
            let start = walk.startTime.addingTimeInterval(pickupBuffer)
            ride.endTime = start.addingTimeInterval(ride.duration)
            ride.startTime = start
            legs[legs.count - 1] = ride
            swapped = true
        }
        guard swapped else { return nil }
        return Route(legs: legs, transfers: Route.transferCount(legs))
    }
}
