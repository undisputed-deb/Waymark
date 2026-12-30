import CoreLocation
import Observation

/// One-shot "When In Use" location.
@MainActor @Observable
final class LocationModel: NSObject, CLLocationManagerDelegate {
    private(set) var isDenied = false
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<Place?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func current() async -> Place? {
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            request()
        }
    }

    private func request() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            isDenied = false
            manager.requestLocation()
        default:
            isDenied = true
            finish(nil)
        }
    }

    private func finish(_ place: Place?) {
        let pending = waiting
        waiting = []
        pending.forEach { $0.resume(returning: place) }
    }

    /// CLLocationManager calls its delegate on the thread that created it (main).
    nonisolated func locationManagerDidChangeAuthorization(_: CLLocationManager) {
        MainActor.assumeIsolated {
            if manager.authorizationStatus != .notDetermined, !waiting.isEmpty { request() }
        }
    }

    nonisolated func locationManager(_: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let point = locations.last?.coordinate else { return }
        MainActor.assumeIsolated {
            finish(Place(name: "Current location", lat: point.latitude, lon: point.longitude))
        }
    }

    nonisolated func locationManager(_: CLLocationManager, didFailWithError _: any Error) {
        MainActor.assumeIsolated { finish(nil) }
    }
}
