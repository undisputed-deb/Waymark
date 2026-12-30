import Foundation
import SwiftData

enum PlaceKind: String, CaseIterable {
    case home, work, favorite, recent
}

@Model
final class SavedPlace {
    var name: String
    var subtitle: String
    var lat: Double
    var lon: Double
    var kindRaw: String
    var date: Date

    init(_ place: Place, kind: PlaceKind, date: Date = .now) {
        name = place.name
        subtitle = place.subtitle
        lat = place.lat
        lon = place.lon
        kindRaw = kind.rawValue
        self.date = date
    }

    var place: Place {
        Place(name: name, subtitle: subtitle, lat: lat, lon: lon)
    }

    var kind: PlaceKind {
        PlaceKind(rawValue: kindRaw) ?? .recent
    }
}

enum PlaceStore {
    static let recentLimit = 10

    /// Home and Work hold one place each; recents and favorites are de-duplicated by coordinate.
    static func save(_ place: Place, as kind: PlaceKind, in context: ModelContext) throws {
        let raw = kind.rawValue
        let existing = try context.fetch(FetchDescriptor<SavedPlace>(
            predicate: #Predicate { $0.kindRaw == raw },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        ))
        let isSingle = kind == .home || kind == .work
        var kept = 0
        for item in existing {
            if isSingle || (item.lat == place.lat && item.lon == place.lon) {
                context.delete(item)
                continue
            }
            kept += 1
            if kind == .recent, kept >= recentLimit { context.delete(item) }
        }
        context.insert(SavedPlace(place, kind: kind))
        try context.save()
    }
}
