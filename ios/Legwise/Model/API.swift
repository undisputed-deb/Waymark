import Foundation

/// Wire format of `GET /plan`.
struct PlanResponse: Decodable {
    var itineraries: [Itinerary]
    var attribution: Attribution?
}

struct Attribution: Decodable, Hashable {
    var text: String
    var url: String

    /// The address comes from the network, so only https is opened.
    var link: URL? {
        URL(string: url).flatMap { $0.scheme?.lowercased() == "https" ? $0 : nil }
    }
}

struct Itinerary: Decodable, Hashable {
    var startTime: Date
    var endTime: Date
    var durationSeconds: Int
    var transfers: Int
    var fare: Fare?
    var legs: [Leg]
}

struct Fare: Decodable, Hashable {
    var amount: Double
    var currency: String
}

enum LegMode: String, Decodable, CaseIterable, Hashable {
    case walk, bike, bikeshare, scooter, car, bus, subway, train, intercity, tram, ferry, other

    init(from decoder: any Decoder) throws {
        self = try LegMode(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .other
    }
}

struct Leg: Decodable, Hashable {
    var mode: LegMode
    var lineName: String?
    var color: String?
    var textColor: String?
    var agency: String?
    var headsign: String?
    var from: Stop
    var to: Stop
    var stops: [Stop] = []
    var startTime: Date
    var endTime: Date
    var realtime = false
    var cancelled = false
    var distanceMeters: Double
    var geometry: Geometry?

    var duration: TimeInterval {
        max(0, endTime.timeIntervalSince(startTime))
    }
}

struct Stop: Decodable, Hashable {
    var name: String
    var lat: Double
    var lon: Double
    var track: String?
    var cancelled = false
}

struct Geometry: Decodable, Hashable {
    var points: String
    var precision: Int
}
