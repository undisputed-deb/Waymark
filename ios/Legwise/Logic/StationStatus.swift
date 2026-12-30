import Foundation

/// Wire format of `GET /status?lines=`.
struct ServiceStatus: Decodable, Equatable {
    struct Alert: Decodable, Hashable {
        var line: String
        var text: String
    }

    struct Elevator: Decodable, Hashable {
        var station: String
        var lines: String
        var equipment: String
        var serving: String
        var estimatedReturn: String?
    }

    var alerts: [Alert]
    var elevators: [Elevator]
}

/// The planner and the MTA elevator feed spell stations differently ("Times Sq-42 St" vs "42nd St - Times Square").
enum StationName {
    private static let synonyms = ["street": "st", "avenue": "av", "ave": "av", "square": "sq", "station": ""]

    static func tokens(_ name: String) -> Set<String> {
        let words = name.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map { word -> String in
                var word = String(word)
                if word.first?.isNumber == true, ["st", "nd", "rd", "th"].contains(where: word.hasSuffix) {
                    word.removeLast(2)
                }
                return synonyms[word] ?? word
            }
        return Set(words.filter { !$0.isEmpty })
    }

    /// Same words, or one name is a shorter form (two words or more) of the other.
    /// Leans toward matching: showing an extra outage is safer than hiding one. Callers also require a shared line.
    static func matches(_ first: String, _ second: String) -> Bool {
        let left = tokens(first)
        let right = tokens(second)
        guard !left.isEmpty, !right.isEmpty else { return false }
        if left == right { return true }
        let (short, long) = left.count < right.count ? (left, right) : (right, left)
        return short.count >= 2 && short.isSubset(of: long)
    }
}

/// Which lines and subway stations of a route the MTA feeds can tell us about.
struct RouteStatusQuery: Equatable {
    struct Station: Equatable {
        var name: String
        var line: String
    }

    var lines: [String]
    var stations: [Station]

    init(route: Route) {
        let legs = route.legs.filter(NYCFare.covers)
        lines = Set(legs.compactMap { $0.lineName.map(Self.line) }).sorted()
        // Where you go down or up: boarding, exit and transfer stations, not the ones you ride through.
        stations = legs.filter { $0.mode == .subway }.flatMap { leg in
            let line = Self.line(leg.lineName ?? "")
            return [Station(name: leg.from.name, line: line), Station(name: leg.to.name, line: line)]
        }
    }

    /// Express variants ("6X") run on the same line as far as alerts and elevators go.
    static func line(_ name: String) -> String {
        let name = name.uppercased()
        return ["6X", "7X", "FX"].contains(name) ? String(name.dropLast()) : name
    }

    /// Outages at one of the route's stations on a line the route uses there.
    func outages(in elevators: [ServiceStatus.Elevator]) -> [ServiceStatus.Elevator] {
        elevators.filter { elevator in
            let served = Set(elevator.lines.split { $0 == "/" || $0 == "," || $0 == " " }.map { Self.line(String($0)) })
            return stations.contains { served.contains($0.line) && StationName.matches($0.name, elevator.station) }
        }
    }
}
