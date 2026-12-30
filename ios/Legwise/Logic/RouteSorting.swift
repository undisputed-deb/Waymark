import Foundation

enum SortKey: String, CaseIterable, Identifiable {
    case time, price, emissions, transfers, walking

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .time: "Fastest"
        case .price: "Price"
        case .emissions: "CO2"
        case .transfers: "Fewest transfers"
        case .walking: "Least walking"
        }
    }
}

struct RouteFilter: Equatable {
    var excluded: Set<LegMode> = []
    var maxWalkMinutes: Int?

    var activeCount: Int {
        excluded.count + (maxWalkMinutes == nil ? 0 : 1)
    }

    func allows(_ route: Route) -> Bool {
        if route.legs.contains(where: { excluded.contains($0.mode) }) { return false }
        if let maxWalkMinutes, route.walkingSeconds > Double(maxWalkMinutes) * 60 { return false }
        return true
    }
}

extension [Route] {
    /// Ties are broken by duration. Unknown fares and unsourced CO2 sort after complete numbers,
    /// and cancelled trips after everything.
    func sorted(by key: SortKey) -> [Route] {
        sorted { first, second in
            if first.isCancelled != second.isCancelled { return second.isCancelled }
            let lhs = first.sortValue(key)
            let rhs = second.sortValue(key)
            return lhs == rhs ? first.duration < second.duration : lhs < rhs
        }
    }

    func winner(_ key: SortKey) -> Route.ID? {
        // No winner while any number is incomplete: an unknown fare could be the cheapest.
        let running = filter { !$0.isCancelled }
        guard running.count > 1, running.allSatisfy({ $0.sortValue(key).0 == 0 }) else { return nil }
        let best = running.sorted(by: key).first
        return best?.id
    }
}

private extension Route {
    /// First element is 1 when the number is incomplete.
    func sortValue(_ key: SortKey) -> (Int, Double) {
        switch key {
        case .time: (0, arrival.timeIntervalSinceReferenceDate)
        case .price: (price.missingFare ? 1 : 0, price.midpoint)
        case .emissions: (co2.hasUnknown ? 1 : 0, co2.kg)
        case .transfers: (0, Double(transfers))
        case .walking: (0, walkingSeconds)
        }
    }
}
