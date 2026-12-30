import MapKit
import Observation

/// MapKit autocomplete.
@MainActor @Observable
final class SearchModel: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var isSearching = false
    private(set) var failed = false
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        // Favor places near the user. Reads the last known fix only, so no permission prompt.
        if let near = CLLocationManager().location?.coordinate {
            completer.region = MKCoordinateRegion(center: near, latitudinalMeters: 50000, longitudinalMeters: 50000)
        }
    }

    func update(_ query: String) {
        failed = false
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            completer.cancel()
            suggestions = []
            isSearching = false
        } else {
            isSearching = true
            completer.queryFragment = query
        }
    }

    /// The completer ignores an unchanged fragment, so clear it first.
    func retry(_ query: String) {
        completer.cancel()
        completer.queryFragment = ""
        update(query)
    }

    func resolve(_ completion: MKLocalSearchCompletion) async -> Place? {
        let request = MKLocalSearch.Request(completion: completion)
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return nil }
        let point = item.placemark.coordinate
        return Place(
            name: item.name ?? completion.title,
            subtitle: completion.subtitle,
            lat: point.latitude,
            lon: point.longitude
        )
    }

    /// MapKit calls its delegate on the main thread.
    nonisolated func completerDidUpdateResults(_: MKLocalSearchCompleter) {
        MainActor.assumeIsolated {
            suggestions = completer.results
            isSearching = false
        }
    }

    nonisolated func completer(_: MKLocalSearchCompleter, didFailWithError _: any Error) {
        MainActor.assumeIsolated {
            suggestions = []
            isSearching = false
            failed = true
        }
    }
}
