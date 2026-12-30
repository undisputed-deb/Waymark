import CoreLocation
import MapKit

/// Everything results need from the outside world, so sample data and tests can stand in.
struct RouteService {
    /// The date is the departure time; nil means now.
    var transit: @Sendable (Place, Place, Date?) async throws -> PlanResponse
    /// A walk or drive leg, or nil when there is none.
    var directions: @Sendable (Place, Place, LegMode) async -> Leg?

    /// Alerts and elevator outages for MTA lines.
    var status: @Sendable ([String]) async throws -> ServiceStatus

    static let live = RouteService(
        transit: { from, to, time in try await backend().plan(from: from, to: to, at: time) },
        directions: { from, to, mode in await mapKitLeg(from: from, to: to, mode: mode) },
        status: { lines in try await backend().status(lines: lines) }
    )

    private static func backend() throws -> BackendClient {
        guard let client = BackendClient.configured else {
            throw PlanError.server("The backend address is not set.")
        }
        return client
    }

    private static func mapKitLeg(from: Place, to: Place, mode: LegMode) async -> Leg? {
        let request = MKDirections.Request()
        request.source = from.mapItem
        request.destination = to.mapItem
        request.transportType = mode == .walk ? .walking : .automobile
        guard let route = try? await MKDirections(request: request).calculate().routes.first else { return nil }
        let line = route.polyline
        var coordinates = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: line.pointCount)
        line.getCoordinates(&coordinates, range: NSRange(location: 0, length: line.pointCount))
        let pickup = mode == .car ? RouteBuilder.pickupBuffer : 0
        let start = Date.now.addingTimeInterval(pickup)
        return Leg(
            mode: mode,
            from: Stop(name: from.name, lat: from.lat, lon: from.lon),
            to: Stop(name: to.name, lat: to.lat, lon: to.lon),
            startTime: start,
            endTime: start.addingTimeInterval(route.expectedTravelTime),
            distanceMeters: route.distance,
            geometry: Geometry(points: Polyline.encode(coordinates), precision: 6)
        )
    }
}

extension Place {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    var mapItem: MKMapItem {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = name
        return item
    }
}

extension Stop {
    var place: Place {
        Place(name: name, lat: lat, lon: lon)
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}
