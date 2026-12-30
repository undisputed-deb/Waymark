#if DEBUG
    import CoreLocation
    import Foundation

    /// Made-up trip around Boston so the UI works without live transit data. Launch with `-sampleData`.
    enum SampleData {
        static var isOn: Bool {
            ProcessInfo.processInfo.arguments.contains("-sampleData")
        }

        static let origin = Place(name: "Current location", lat: 42.3876, lon: -71.0995)
        static let home = Place(name: "Sample Home", subtitle: "Somerville", lat: 42.3967, lon: -71.1224)
        static let work = Place(name: "Sample Office", subtitle: "Seaport, Boston", lat: 42.3519, lon: -71.0455)

        static let service = RouteService(
            transit: { from, to, time in plan(from: from, to: to, at: time) },
            directions: { from, to, mode in leg(mode, from: from, to: to) },
            status: { _ in status }
        )

        static let status = ServiceStatus(
            alerts: [.init(line: "RED", text: "Sample alert: trains are running with delays.")],
            elevators: [.init(
                station: "South Station", lines: "RED", equipment: "Sample elevator",
                serving: "street to platform", estimatedReturn: nil
            )]
        )

        static func leg(_ mode: LegMode, from: Place, to: Place, startingIn minutes: Double = 3) -> Leg {
            let meters = CLLocation(latitude: from.lat, longitude: from.lon)
                .distance(from: CLLocation(latitude: to.lat, longitude: to.lon)) * 1.25
            let speed = mode == .walk ? 1.3 : 7.0
            return make(mode, from: from, to: to, start: minutes, length: meters / speed / 60, meters: meters)
        }

        // swiftlint:disable:next function_parameter_count
        private static func make(
            _ mode: LegMode, from: Place, to: Place, start: Double, length: Double, meters: Double, now: Date = .now
        ) -> Leg {
            let begin = now.addingTimeInterval(start * 60)
            let middle = CLLocationCoordinate2D(latitude: from.lat, longitude: to.lon)
            return Leg(
                mode: mode,
                from: Stop(name: from.name, lat: from.lat, lon: from.lon),
                to: Stop(name: to.name, lat: to.lat, lon: to.lon),
                startTime: begin,
                endTime: begin.addingTimeInterval(length * 60),
                distanceMeters: meters,
                geometry: Geometry(
                    points: Polyline.encode([from.coordinate, middle, to.coordinate]),
                    precision: 6
                )
            )
        }

        static func plan(from: Place, to: Place, at time: Date? = nil) -> PlanResponse {
            let now = time ?? .now
            let davis = Place(name: "Davis", lat: 42.3967, lon: -71.1218)
            let south = Place(name: "South Station", lat: 42.3523, lon: -71.0552)
            let sullivan = Place(name: "Sullivan Square", lat: 42.3840, lon: -71.0768)

            var red = make(.subway, from: davis, to: south, start: 16, length: 19, meters: 8900, now: now)
            red.lineName = "Red"
            // Borrowed MTA agency name, so the sample shows fares, alerts and the fare cap.
            red.agency = "MTA New York City Transit"
            red.color = "#DA291C"
            red.headsign = "Ashmont"
            red.realtime = true
            red.from.track = "2"
            red.stops = ["Porter", "Harvard", "Central", "Kendall/MIT", "Charles/MGH", "Park Street"]
                .map { Stop(name: $0, lat: 42.37, lon: -71.09) }

            var bus = make(.bus, from: sullivan, to: south, start: 11, length: 27, meters: 6200, now: now)
            bus.lineName = "92"
            bus.agency = "MTA New York City Transit"
            bus.headsign = "Downtown"

            let subway = [
                make(.walk, from: from, to: davis, start: 2, length: 13, meters: 1000, now: now),
                red,
                make(.walk, from: south, to: to, start: 35, length: 11, meters: 850, now: now),
            ]
            let busTrip = [
                make(.walk, from: from, to: sullivan, start: 1, length: 9, meters: 700, now: now),
                bus,
                make(.walk, from: south, to: to, start: 38, length: 11, meters: 850, now: now),
            ]
            return PlanResponse(
                itineraries: [subway, busTrip].map { legs in
                    Itinerary(
                        startTime: legs.first?.startTime ?? .now,
                        endTime: legs.last?.endTime ?? .now,
                        durationSeconds: 0,
                        transfers: 0,
                        legs: legs
                    )
                },
                attribution: Attribution(
                    text: "Sample data, not real service",
                    url: "https://transitous.org/sources/"
                )
            )
        }
    }
#endif
