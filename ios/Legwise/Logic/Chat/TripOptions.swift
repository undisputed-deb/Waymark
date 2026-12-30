import Foundation

/// The three ways to make one trip, picked out of the planner's routes.
struct TripOptions {
    static let walkable: TimeInterval = 30 * 60

    var trip: Trip
    var walk: Route?
    var walkSeconds: TimeInterval?
    /// Fastest first, cancelled ones left out.
    var transit: [Route]
    var ride: Route?
    var problem: String?

    init(trip: Trip, routes: [Route], walkSeconds: TimeInterval?, problem: String?) {
        self.trip = trip
        self.walkSeconds = walkSeconds
        self.problem = problem
        walk = routes.first(where: TravelWay.walk.includes)
        transit = routes.filter { $0.usesTransit && !$0.usesRideshare && !$0.isCancelled }.sorted(by: .time)
        // Door to door by car, not the ride + transit mixes.
        ride = routes.first { !$0.legs.isEmpty && $0.legs.allSatisfy { $0.mode == .car } }
    }

    var best: Route? {
        transit.first
    }

    /// A second choice that uses different lines.
    var alternative: Route? {
        func lines(_ route: Route) -> [String?] {
            route.legs.filter(\.mode.isTransit).map(\.lineName)
        }
        guard let best else { return nil }
        return transit.dropFirst().first { lines($0) != lines(best) }
    }

    var isWalkable: Bool {
        walkSeconds.map { $0 <= Self.walkable } ?? false
    }
}
