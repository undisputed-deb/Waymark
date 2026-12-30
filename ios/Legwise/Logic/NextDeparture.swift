import Foundation

/// "Miss this one?": the next run of the route's first transit line, from a second /plan call.
struct NextDeparture: Equatable {
    var departure: Date
    var arrival: Date
    var realtime: Bool

    /// Where and when to plan from, or nil when we can't answer honestly.
    static func question(for route: Route) -> (leg: Leg, time: Date)? {
        // A route that ends in a ride arrives when the car does, which the transit planner can't tell us.
        guard let leg = route.legs.first(where: \.mode.isTransit), leg.lineName != nil,
              route.legs.last?.mode != .car
        else { return nil }
        // The planner rounds down to the minute, so ask for one minute later.
        return (leg, leg.startTime.addingTimeInterval(60))
    }

    /// The earliest later run of the same line from the same stop. nil when the planner didn't offer one.
    static func find(after missed: Leg, in itineraries: [Itinerary]) -> NextDeparture? {
        itineraries.compactMap { itinerary -> NextDeparture? in
            guard let leg = itinerary.legs.first(where: \.mode.isTransit),
                  leg.mode == missed.mode, leg.lineName == missed.lineName,
                  StationName.matches(leg.from.name, missed.from.name),
                  leg.startTime > missed.startTime, !leg.isCancelled
            else { return nil }
            return NextDeparture(departure: leg.startTime, arrival: itinerary.endTime, realtime: leg.realtime)
        }
        .min { ($0.departure, $0.arrival) < ($1.departure, $1.arrival) }
    }
}
