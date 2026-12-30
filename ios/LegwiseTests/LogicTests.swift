import CoreLocation
import Foundation
@testable import Legwise
import SwiftData
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private let mile = Emissions.metersPerMile

private func leg(_ mode: LegMode, minutes: Double = 10, meters: Double = mile, at offset: Double = 0) -> Leg {
    Leg(
        mode: mode,
        from: Stop(name: "A", lat: 42, lon: -71),
        to: Stop(name: "B", lat: 42.1, lon: -71.1),
        startTime: start.addingTimeInterval(offset * 60),
        endTime: start.addingTimeInterval((offset + minutes) * 60),
        distanceMeters: meters
    )
}

private func route(_ legs: Leg...) -> Route {
    Route(legs: legs, transfers: Route.transferCount(legs))
}

struct EmissionsTests {
    @Test(arguments: [
        (LegMode.walk, 0.0), (.bike, 0), (.bus, 0.066), (.subway, 0.093), (.tram, 0.093),
        (.train, 0.133), (.car, 0.297 / 0.58),
    ])
    func factorPerMile(mode: LegMode, expected: Double) {
        #expect(abs(Emissions.estimate(for: [leg(mode)]).kg - expected) < 1e-9)
    }

    @Test(arguments: [LegMode.scooter, .ferry, .other])
    func unsourcedModesAreFlagged(mode: LegMode) {
        #expect(Emissions.estimate(for: [leg(mode)]).hasUnknown)
    }

    @Test func badDistancesCountAsZero() {
        #expect(Emissions.estimate(for: [leg(.bus, meters: -5), leg(.bus, meters: .nan)]).kg == 0)
    }

    @Test func savingAgainstDriving() {
        let co2 = Emissions.estimate(for: [leg(.bus)])
        #expect(Emissions.percentLessThanDriving(co2, meters: mile) == 78)
        #expect(Emissions.percentLessThanDriving(Emissions.estimate(for: [leg(.car)]), meters: mile) == nil)
        #expect(Emissions.percentLessThanDriving(co2, meters: nil) == nil)
    }
}

struct PricingTests {
    @Test func rideRange() {
        // mid = 4 + 1.75 * 2 + 0.34 * 10 = 10.9, then +/- 35% and rounded
        let range = RideEstimate.range(meters: 2 * mile, seconds: 600)
        #expect(range.low == 7)
        #expect(range.high == 15)
        #expect(!range.missingFare)
    }

    @Test func walkIsFreeAndTransitFareIsUnknown() {
        #expect(Format.price(route(leg(.walk)).price) == "Free")
        #expect(Format.price(route(leg(.bus)).price) == "Fare not available")
        #expect(Format.price(route(leg(.car), leg(.bus)).price).hasSuffix("+ fare"))
    }
}

struct SortingTests {
    let ride = route(leg(.car, minutes: 10, meters: 3 * mile))
    let walk = route(leg(.walk, minutes: 50))
    let bus = route(leg(.walk, minutes: 5), leg(.bus, minutes: 20, meters: 3 * mile, at: 5))
    var all: [Route] {
        [bus, walk, ride]
    }

    @Test func orders() {
        #expect(all.sorted(by: .time).map(\.id) == [ride.id, bus.id, walk.id])
        // unknown bus fare sorts last
        #expect(all.sorted(by: .price).map(\.id) == [walk.id, ride.id, bus.id])
        #expect(all.sorted(by: .emissions).map(\.id) == [walk.id, bus.id, ride.id])
        #expect(all.sorted(by: .walking).map(\.id) == [ride.id, bus.id, walk.id])
    }

    @Test func transfers() {
        let two = route(leg(.bus), leg(.walk), leg(.subway))
        #expect(two.transfers == 1)
        #expect([two, ride].sorted(by: .transfers).first?.id == ride.id)
    }

    @Test func noWinnerForASingleRoute() {
        #expect([ride].winner(.time) == nil)
        #expect(all.winner(.time) == ride.id)
    }

    @Test func noCheapestWhileAFareIsUnknown() {
        #expect(all.winner(.price) == nil)
        #expect([ride, walk].winner(.price) == walk.id)
    }

    @Test func filters() {
        var filter = RouteFilter()
        filter.excluded = [.car]
        filter.maxWalkMinutes = 10
        #expect(all.filter(filter.allows).map(\.id) == [bus.id])
        #expect(filter.activeCount == 2)
    }
}

struct RouteBuilderTests {
    let itinerary = Itinerary(
        startTime: start, endTime: start, durationSeconds: 0, transfers: 0,
        legs: [leg(.walk, minutes: 15), leg(.subway, minutes: 10, at: 15), leg(.walk, minutes: 4, at: 25)]
    )

    @Test func onlyLongEndWalksAreSwapped() {
        let walks = RouteBuilder.longWalks(in: itinerary)
        #expect(walks.first != nil)
        #expect(walks.last == nil)
    }

    @Test func rideArrivesBeforeTheTrain() throws {
        let mixed = try #require(RouteBuilder.mixed(
            itinerary,
            firstRide: leg(.car, minutes: 5),
            lastRide: nil,
            now: start
        ))
        #expect(mixed.legs[0].mode == .car)
        #expect(mixed.legs[0].endTime == mixed.legs[1].startTime.addingTimeInterval(-RouteBuilder.pickupBuffer))
        #expect(mixed.legs[0].duration == 300)
    }

    @Test func noRideInThePast() {
        // The ride would start at minute 7, so it must be requested by minute 4.
        let ride = leg(.car, minutes: 5)
        let late = start.addingTimeInterval(5 * 60)
        #expect(RouteBuilder.mixed(itinerary, firstRide: ride, lastRide: nil, now: late) == nil)
    }

    @Test func noRideSlowerThanTheWalk() {
        let slow = leg(.car, minutes: 12)
        #expect(RouteBuilder.mixed(itinerary, firstRide: slow, lastRide: nil, now: start) == nil)
    }

    @Test func nothingToSwap() {
        #expect(RouteBuilder.mixed(itinerary, firstRide: nil, lastRide: nil) == nil)
    }
}

struct PolylineTests {
    @Test func roundTrip() {
        let points = [CLLocationCoordinate2D(latitude: 42.36, longitude: -71.06),
                      CLLocationCoordinate2D(latitude: 42.37, longitude: -71.05)]
        let decoded = Polyline.decode(Polyline.encode(points), precision: 6)
        #expect(decoded.count == 2)
        #expect(abs(decoded[1].latitude - 42.37) < 1e-6)
        #expect(abs(decoded[1].longitude + 71.05) < 1e-6)
    }

    @Test(arguments: ["", "~", "~~~~~~~~~~~~~~~~~~~~~~~~", "\u{1F600}", "_p~iF"])
    func garbageDoesNotCrash(text: String) {
        #expect(Polyline.decode(text, precision: 99).count <= 1)
    }
}

struct DeepLinkTests {
    let from = Place(name: "Home & Co", lat: 42.1, lon: -71.1)
    let to = Place(name: "Work", lat: 42.2, lon: -71.2)

    @Test func uber() throws {
        let url = try #require(RideProvider.uber.link(from: from, to: to)).app
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.host() == "m.uber.com")
        #expect(items.contains(URLQueryItem(name: "pickup[nickname]", value: "Home & Co")))
        #expect(items.contains(URLQueryItem(name: "dropoff[latitude]", value: "42.2")))
    }

    @Test func lyft() throws {
        let link = try #require(RideProvider.lyft.link(from: from, to: to))
        #expect(link.app.scheme == "lyft")
        #expect(link.web?.host() == "ride.lyft.com")
        #expect(link.app.absoluteString.contains("destination%5Blongitude%5D=-71.2"))
    }
}

struct BackendTests {
    let json = """
    {"itineraries":[{"startTime":"2026-01-15T14:00:00Z","endTime":"2026-01-15T14:15:00Z","durationSeconds":900,
    "transfers":0,"fare":null,"legs":[{"mode":"hovercraft","lineName":null,"color":null,"textColor":null,
    "agency":null,"headsign":null,
    "from":{"id":null,"name":"","lat":42.36,"lon":-71.06,"track":null,"cancelled":false},
    "to":{"id":"b","name":"B","lat":42.37,"lon":-71.05,"track":"2","cancelled":true},"stops":[],
    "startTime":"2026-01-15T14:00:00Z","endTime":"2026-01-15T14:15:00Z","realtime":true,"cancelled":false,
    "distanceMeters":2300,"geometry":null}]}],"attribution":{"text":"T","url":"https://transitous.org/sources/"}}
    """

    @Test func decodesContractAndUnknownMode() throws {
        let response = try BackendClient.decode(Data(json.utf8), status: 200)
        #expect(response.itineraries.first?.legs.first?.mode == .other)
        #expect(response.itineraries.first?.legs.first?.isCancelled == true)
    }

    @Test(arguments: [
        (503, #"{"error":{"code":"not_configured","message":""}}"#, PlanError.notConfigured),
        (429, #"{"error":{"code":"rate_limited","message":""}}"#, .rateLimited),
        (200, "<html>", .badResponse),
    ])
    func errors(status: Int, body: String, expected: PlanError) {
        #expect(throws: expected) { try BackendClient.decode(Data(body.utf8), status: status) }
    }

    @Test func planURL() throws {
        let client = try BackendClient(baseURL: #require(URL(string: "http://127.0.0.1:8787")))
        let url = client.planURL(from: Place(name: "", lat: 1.5, lon: -2), to: Place(name: "", lat: 3, lon: 4))
        #expect(url?.absoluteString == "http://127.0.0.1:8787/plan?from=1.5000,-2.0000&to=3.0000,4.0000")
    }

    @MainActor @Test func configuredFromInfoPlist() {
        #expect(BackendClient.configured?.baseURL.absoluteString == "http://127.0.0.1:8787")
    }
}

@MainActor
struct ResultsModelTests {
    let from = SampleData.origin
    let to = SampleData.work

    @Test func buildsDirectTransitAndMixedRoutes() async {
        let model = ResultsModel(service: SampleData.service)
        await model.load(from: from, to: to)
        #expect(model.phase == .loaded)
        #expect(model.routes.contains { $0.usesRideshare && $0.usesTransit })
        #expect(model.routes.contains { $0.usesRideshare && !$0.usesTransit })
    }

    @Test func keepsRideWhenTransitFails() async {
        var service = SampleData.service
        service.transit = { _, _, _ in throw PlanError.notConfigured }
        let model = ResultsModel(service: service)
        await model.load(from: from, to: to)
        #expect(model.phase == .loaded)
        #expect(model.transitProblem == PlanError.notConfigured.message)
        #expect(!model.routes.isEmpty)
    }

    @Test func failsWhenNothingWorks() async {
        let model = ResultsModel(service: RouteService(
            transit: { _, _, _ in throw PlanError.offline },
            directions: { _, _, _ in nil },
            status: { _ in throw PlanError.offline }
        ))
        await model.load(from: from, to: to)
        #expect(model.phase == .failed(PlanError.offline.message))
    }
}

@MainActor
struct PlaceStoreTests {
    @Test func homeIsUniqueAndRecentsAreCapped() throws {
        let container = try ModelContainer(
            for: SavedPlace.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        try PlaceStore.save(SampleData.home, as: .home, in: context)
        try PlaceStore.save(SampleData.work, as: .home, in: context)
        for index in 0 ..< 15 {
            try PlaceStore.save(Place(name: "\(index)", lat: Double(index), lon: 0), as: .recent, in: context)
        }
        try PlaceStore.save(Place(name: "14", lat: 14, lon: 0), as: .recent, in: context)
        let all = try context.fetch(FetchDescriptor<SavedPlace>())
        #expect(all.filter { $0.kind == .home }.map(\.name) == [SampleData.work.name])
        #expect(all.filter { $0.kind == .recent }.count == PlaceStore.recentLimit)
    }
}

struct ReviewFixTests {
    @Test func fastestMeansArrivingFirst() {
        let short = route(leg(.car, minutes: 10, at: 30))
        let long = route(leg(.walk, minutes: 20))
        #expect([short, long].sorted(by: .time).first?.id == long.id)
    }

    @Test func cancelledTripsSortLastWithoutTags() {
        var train = leg(.subway, minutes: 1)
        train.from.cancelled = true
        let gone = route(train)
        let walk = route(leg(.walk, minutes: 30))
        let ride = route(leg(.car, minutes: 20))
        for key in SortKey.allCases {
            #expect([gone, walk, ride].sorted(by: key).last?.id == gone.id)
            #expect([gone, walk, ride].winner(key) != gone.id)
        }
        #expect(Format.spoken(gone).hasPrefix("Cancelled."))
    }

    @Test func spokenRowSaysWhenAndWhetherLive() {
        var train = leg(.subway, at: 5)
        train.realtime = true
        let text = Format.spoken(route(leg(.walk, minutes: 5), train))
        #expect(text.hasPrefix("Leave \(Format.time(start)), arrive"))
        #expect(text.contains("Subway departs \(Format.time(train.startTime)), live."))
    }

    @Test func rentalsAndIntercity() {
        #expect(route(leg(.bikeshare)).co2.hasUnknown)
        #expect(route(leg(.bikeshare)).price.missingFare)
        #expect(Format.price(route(leg(.bike)).price) == "Free")
        #expect(route(leg(.intercity)).co2.kg == 0.096)
    }

    @Test func releaseNeedsHTTPS() throws {
        let plain = try #require(URL(string: "http://example.com"))
        let secure = try #require(URL(string: "https://example.com"))
        #expect(!BackendClient.accepts(plain, allowingHTTP: false))
        #expect(BackendClient.accepts(plain, allowingHTTP: true))
        #expect(BackendClient.accepts(secure, allowingHTTP: false))
    }

    @Test(arguments: ["http://a.example", "tel:123", "legwise://x", ""])
    func onlyHTTPSAttributionOpens(url: String) {
        #expect(Attribution(text: "", url: url).link == nil)
        #expect(Attribution(text: "", url: "https://a.example").link != nil)
    }
}

@MainActor
struct ResultsFixTests {
    @Test func namesTripEndsAndDropsTheSecondWalk() async {
        var service = SampleData.service
        service.transit = { from, to, _ in
            var response = SampleData.plan(from: Place(name: "START", lat: from.lat, lon: from.lon),
                                           to: Place(name: "END", lat: to.lat, lon: to.lon))
            var walk = response.itineraries[0]
            walk.legs = [walk.legs[0]]
            response.itineraries.append(walk)
            return response
        }
        service.directions = { from, to, mode in SampleData.leg(mode, from: from, to: to, startingIn: 0) }
        let model = ResultsModel(service: service)
        await model.load(from: SampleData.origin, to: SampleData.work)
        #expect(model.routes.filter { $0.legs.allSatisfy { $0.mode == .walk } }.count <= 1)
        let names = model.routes.flatMap(\.legs).flatMap { [$0.from.name, $0.to.name] }
        #expect(!names.contains("START") && !names.contains("END"))
        #expect(names.contains(SampleData.work.name))
    }

    @Test func olderLoadCannotOverwriteNewer() async throws {
        var service = SampleData.service
        service.transit = { from, to, _ in
            guard from.name == "slow" else { throw PlanError.busy }
            try await Task.sleep(for: .milliseconds(300))
            return SampleData.plan(from: from, to: to)
        }
        let model = ResultsModel(service: service)
        var slow = SampleData.origin
        slow.name = "slow"
        let older = Task { await model.load(from: slow, to: SampleData.work) }
        try await Task.sleep(for: .milliseconds(50))
        await model.load(from: SampleData.origin, to: SampleData.work)
        await older.value
        #expect(model.transitProblem == PlanError.busy.message)
        #expect(model.attribution == nil)
    }
}
