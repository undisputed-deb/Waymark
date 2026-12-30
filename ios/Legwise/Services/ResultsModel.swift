import Foundation
import Observation

@MainActor @Observable
final class ResultsModel {
    enum Phase: Equatable {
        case loading, loaded, failed(String)
    }

    private(set) var phase = Phase.loading
    private(set) var routes: [Route] = []
    private(set) var attribution: Attribution?
    /// Set when transit failed but walk or ride options are still shown.
    private(set) var transitProblem: String?
    /// Set even when the walk is too long to offer as a route.
    private(set) var walkSeconds: TimeInterval?
    var sort = SortKey.time
    var filter = RouteFilter()

    private let service: RouteService
    /// Longest direct walk worth offering.
    private let maxWalk: TimeInterval = 3 * 60 * 60
    /// Only the newest load may publish its results.
    private var generation = 0

    init(service: RouteService, sort: SortKey = .time) {
        self.service = service
        self.sort = sort
    }

    var visible: [Route] {
        routes.filter(filter.allows).sorted(by: sort)
    }

    func load(from: Place, to: Place) async {
        generation += 1
        let current = generation
        phase = .loading
        transitProblem = nil
        attribution = nil

        async let walk = service.directions(from, to, .walk)
        async let ride = service.directions(from, to, .car)
        async let plan = transit(from: from, to: to)
        let (walkLeg, rideLeg, transitResult) = await (walk, ride, plan)

        walkSeconds = walkLeg?.duration
        var found: [Route] = []
        if let walkLeg, walkLeg.duration <= maxWalk {
            found.append(Route(legs: [walkLeg], transfers: 0))
        }
        // City trips only: a cross-country "ride" is a price nobody can use.
        let tooFar = (rideLeg?.distanceMeters ?? 0) > Self.maxTripMeters
        if let rideLeg, !tooFar {
            found.append(Route(legs: [rideLeg], transfers: 0))
        }

        var problem: String?
        var credit: Attribution?
        switch transitResult {
        case let .success(response):
            credit = response.attribution
            // MapKit's walk already covers a walk-only answer.
            let itineraries = response.itineraries
                .filter { itinerary in
                    !itinerary.legs.isEmpty && (walkLeg == nil || itinerary.legs.contains { $0.mode != .walk })
                }
                .map { Self.naming($0, from: from, to: to) }
            found += itineraries.map { Route(legs: $0.legs, transfers: $0.transfers) }
            // ponytail: mixes from the first 3 itineraries only, to stay under MapKit's request throttle.
            for itinerary in itineraries.prefix(3) {
                if let mixed = await mix(itinerary) { found.append(mixed) }
            }
        case let .failure(error):
            problem = error.message
        }
        if Task.isCancelled || current != generation { return }
        if tooFar, found.isEmpty {
            problem = "These places are more than 100 miles apart. Legwise plans city trips."
        }

        attribution = credit

        routes = found.map { route in
            var route = route
            route.directMeters = rideLeg?.distanceMeters
            return route
        }
        transitProblem = problem
        phase = routes.isEmpty && problem != nil ? .failed(problem ?? "") : .loaded
    }

    private static let maxTripMeters = 160_934.0

    /// The planner calls the trip's own ends "START" and "END".
    private static func naming(_ itinerary: Itinerary, from: Place, to: Place) -> Itinerary {
        func name(_ stop: Stop) -> Stop {
            var stop = stop
            if stop.name == "START" { stop.name = from.name }
            if stop.name == "END" { stop.name = to.name }
            return stop
        }
        var itinerary = itinerary
        itinerary.legs = itinerary.legs.map { leg in
            var leg = leg
            leg.from = name(leg.from)
            leg.to = name(leg.to)
            return leg
        }
        return itinerary
    }

    private func transit(from: Place, to: Place) async -> Result<PlanResponse, PlanError> {
        do {
            return try await .success(service.transit(from, to, nil))
        } catch let error as PlanError {
            return .failure(error)
        } catch {
            return .failure(.server("Couldn't get transit routes."))
        }
    }

    private func mix(_ itinerary: Itinerary) async -> Route? {
        let walks = RouteBuilder.longWalks(in: itinerary)
        var first: Leg?
        var last: Leg?
        if let leg = walks.first { first = await service.directions(leg.from.place, leg.to.place, .car) }
        if let leg = walks.last { last = await service.directions(leg.from.place, leg.to.place, .car) }
        return RouteBuilder.mixed(itinerary, firstRide: first, lastRide: last)
    }
}
