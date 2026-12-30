import MapKit

/// Typed place name to a real place, favoring ones near the user.
enum PlaceSearch {
    static func find(_ query: String, near: Place?) async -> Place? {
        for candidate in candidates(query) {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = candidate
            if let near {
                request.region = MKCoordinateRegion(
                    center: near.coordinate, latitudinalMeters: 50000, longitudinalMeters: 50000
                )
            }
            // The region above is only a hint: Apple still returns places on other continents.
            let items = await (try? MKLocalSearch(request: request).start().mapItems) ?? []
            if let item = items.first(where: {
                isUsable(country: $0.placemark.isoCountryCode, at: $0.placemark.coordinate, near: near)
            }) {
                let point = item.placemark.coordinate
                return Place(
                    name: item.name ?? candidate,
                    subtitle: item.placemark.title ?? "",
                    lat: point.latitude,
                    lon: point.longitude
                )
            }
        }
        return nil
    }

    private static let maxMeters = 160_934.0

    /// Legwise is US only, and plans trips up to 100 miles.
    static func isUsable(country: String?, at point: CLLocationCoordinate2D, near: Place?) -> Bool {
        guard country == "US" else { return false }
        guard let near else { return true }
        let start = CLLocation(latitude: near.coordinate.latitude, longitude: near.coordinate.longitude)
        return CLLocation(latitude: point.latitude, longitude: point.longitude).distance(from: start) <= maxMeters
    }

    // ponytail: a handful of Bengali spellings; Apple's search rarely reads Bengali script.
    private static let bengaliWords = [
        "শেপার্ড": "shepard", "হল": "hall", "স্টেশন": "station", "পার্ক": "park", "অ্যাভিনিউ": "avenue",
        "স্কয়ার": "square", "পেন": "penn", "টাইমস": "times", "সেন্ট্রাল": "central", "গ্র্যান্ড": "grand",
        "সিটি": "city", "কলেজ": "college", "স্ট্রিট": "street", "এয়ারপোর্ট": "airport",
    ]

    /// The query as typed, then in Latin words, then with up to two trailing words dropped:
    /// Apple finds nothing for some spellings ("shephard hall ccny").
    static func candidates(_ query: String) -> [String] {
        let digits = String(query.map { character in
            "০১২৩৪৫৬৭৮৯".firstIndex(of: character)
                .map { Character("\("০১২৩৪৫৬৭৮৯".distance(from: "০১২৩৪৫৬৭৮৯".startIndex, to: $0))") } ?? character
        })
        let latin = digits.split(separator: " ").map { bengaliWords[String($0)] ?? String($0) }
        var all = [digits, latin.joined(separator: " ")]
        for drop in 1 ... 2 where latin.count > drop {
            all.append(latin.dropLast(drop).joined(separator: " "))
        }
        return all.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}
