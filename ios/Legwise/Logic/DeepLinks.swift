import Foundation

struct RideLink {
    var app: URL
    var web: URL?
}

enum RideProvider: String, CaseIterable, Identifiable {
    case uber = "Uber"
    case lyft = "Lyft"

    var id: String {
        rawValue
    }

    /// Parameter names are best known values. Needs testing on a real phone.
    func link(from pickup: Place, to dropoff: Place) -> RideLink? {
        switch self {
        case .uber:
            let url = Self.url("https://m.uber.com/ul/", [
                ("action", "setPickup"),
                ("pickup[latitude]", "\(pickup.lat)"),
                ("pickup[longitude]", "\(pickup.lon)"),
                ("pickup[nickname]", pickup.name),
                ("dropoff[latitude]", "\(dropoff.lat)"),
                ("dropoff[longitude]", "\(dropoff.lon)"),
                ("dropoff[nickname]", dropoff.name),
            ])
            return url.map { RideLink(app: $0, web: nil) }
        case .lyft:
            let items = [
                ("id", "lyft"),
                ("pickup[latitude]", "\(pickup.lat)"),
                ("pickup[longitude]", "\(pickup.lon)"),
                ("destination[latitude]", "\(dropoff.lat)"),
                ("destination[longitude]", "\(dropoff.lon)"),
            ]
            guard let app = Self.url("lyft://ridetype", items) else { return nil }
            return RideLink(app: app, web: Self.url("https://ride.lyft.com/u", items))
        }
    }

    private static func url(_ base: String, _ items: [(String, String)]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = items.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components?.url
    }
}
