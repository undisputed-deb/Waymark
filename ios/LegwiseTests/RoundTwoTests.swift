import Foundation
@testable import Legwise
import Testing

private let base = Date(timeIntervalSince1970: 1_800_000_000)

private typealias Ends = (from: String, to: String)

private func make(_ mode: LegMode, _ line: String?, _ ends: Ends, _ span: (Double, Double), _ meters: Double) -> Leg {
    let isMTA = mode == .subway || mode == .bus
    return Leg(
        mode: mode, lineName: line, agency: isMTA ? "MTA New York City Transit" : nil,
        from: Stop(name: ends.from, lat: 40.7, lon: -73.9), to: Stop(name: ends.to, lat: 40.8, lon: -73.9),
        startTime: base.addingTimeInterval(span.0 * 60), endTime: base.addingTimeInterval(span.1 * 60),
        distanceMeters: meters
    )
}

private func leg(
    _ mode: LegMode, line: String? = nil, from: String = "A", to: String = "B",
    start: Double = 0, end: Double = 10, meters: Double = 3000
) -> Leg {
    make(mode, line, (from, to), (start, end), meters)
}

private func route(_ legs: Leg...) -> Route {
    Route(legs: legs, transfers: 0)
}

struct TradeOffTests {
    @Test func saysWhatTheTimeSavedCosts() throws {
        let transit = route(leg(.subway, line: "1", end: 30))
        let ride = route(leg(.car, end: 24, meters: 8000))
        let tradeOff = try #require(TradeOff(routes: [transit, ride]))
        let extra = Format.dollars((ride.price.midpoint - 3).rounded())
        #expect(tradeOff.sentence == "Ride saves 6 min for about \(extra) more.")
        #expect(tradeOff.options.map(\.kind) == [.transit, .ride])
    }

    @Test func slowerRideLeadsWithTransit() throws {
        let tradeOff = try #require(TradeOff(routes: [
            route(leg(.subway, line: "1", end: 20)), route(leg(.car, end: 25, meters: 8000)),
        ]))
        #expect(tradeOff.sentence.hasPrefix("Transit is 5 min sooner and about "))
    }

    @Test func unknownFareIsNotCompared() throws {
        let tradeOff = try #require(TradeOff(routes: [route(leg(.train, end: 30)), route(leg(.car, end: 20))]))
        #expect(tradeOff.sentence.contains("fare is unknown"))
    }

    @Test func oneKindIsNoTradeOff() {
        #expect(TradeOff(routes: [route(leg(.subway, line: "1")), route(leg(.walk))]) == nil)
    }
}

struct NextDepartureTests {
    private func itinerary(_ legs: Leg...) -> Itinerary {
        Itinerary(
            startTime: legs[0].startTime, endTime: legs[legs.count - 1].endTime,
            durationSeconds: 0, transfers: 0, legs: legs
        )
    }

    @Test func picksTheEarliestLaterRunOfTheSameLine() {
        let missed = leg(.subway, line: "1", start: 5)
        let found = NextDeparture.find(after: missed, in: [
            itinerary(leg(.subway, line: "1", start: 5, end: 20)),
            itinerary(leg(.subway, line: "2", start: 7, end: 20)),
            itinerary(leg(.subway, line: "1", start: 20, end: 35)),
            itinerary(leg(.subway, line: "1", start: 12, end: 27)),
        ])
        #expect(found?.departure == base.addingTimeInterval(12 * 60))
        #expect(found?.arrival == base.addingTimeInterval(27 * 60))
    }

    @Test func saysNothingWhenThereIsNone() {
        let missed = leg(.subway, line: "1", start: 5)
        #expect(NextDeparture.find(after: missed, in: [itinerary(leg(.bus, line: "M4", start: 9))]) == nil)
    }

    @Test func noQuestionForARouteEndingInARide() {
        #expect(NextDeparture.question(for: route(leg(.subway, line: "1"), leg(.car))) == nil)
    }
}

struct StationStatusTests {
    @Test(arguments: [
        ("Times Sq-42 St", "42nd Street - Times Square"),
        ("Grand Central-42 St", "Grand Central - 42 St"),
        ("81 St-Museum of Natural History", "81 St"),
    ])
    func stationSpellingsMatch(first: String, second: String) {
        #expect(StationName.matches(first, second))
    }

    @Test(arguments: [
        ("42 St-Bryant Park", "42 St-Port Authority"),
        ("125 St", "135 St"),
        ("Canal", "Canal St"),
    ])
    func differentStationsDoNot(first: String, second: String) {
        #expect(!StationName.matches(first, second))
    }

    @Test func outageNeedsTheStationAndTheLine() {
        let query = RouteStatusQuery(route: route(leg(.subway, line: "1", from: "168 St-Washington Hts", to: "96 St")))
        func outage(_ station: String, _ lines: String) -> ServiceStatus.Elevator {
            .init(station: station, lines: lines, equipment: "EL1", serving: "platform", estimatedReturn: nil)
        }
        let found = query.outages(in: [
            outage("168 St", "1/A/C"), outage("96 St", "B/C"), outage("72 St", "1/2/3"),
        ])
        #expect(found.map(\.station) == ["168 St"])
        #expect(query.lines == ["1"])
    }

    @Test func decodesTheStatusContract() throws {
        let json = """
        {"alerts":[{"line":"1","text":"Delays"}],"elevators":[{"station":"96 St","lines":"1/2/3",
        "equipment":"EL1","serving":"street","estimatedReturn":null}]}
        """
        let status = try JSONDecoder().decode(ServiceStatus.self, from: Data(json.utf8))
        #expect(status.alerts.count == 1)
        #expect(status.elevators.first?.estimatedReturn == nil)
    }

    @Test func planAndStatusAddresses() throws {
        let client = try BackendClient(baseURL: #require(URL(string: "http://localhost:8787")))
        let place = Place(name: "x", lat: 40.7, lon: -73.9)
        let plan = try #require(client.planURL(from: place, to: place, at: base))
        #expect(plan.absoluteString.contains("time=2027-01-15T08"))
        #expect(client.statusURL(lines: ["1", "M50"])?.absoluteString.contains("status?lines=1,M50") == true)
    }
}

struct FareCapTests {
    @Test func countsOnlyTheLastSevenDays() {
        let day = 24.0 * 60 * 60
        let dates = [base, base.addingTimeInterval(-6 * day), base.addingTimeInterval(-7 * day)]
        #expect(FareCap.ridesTaken(dates, now: base) == 2)
        #expect(FareCap.ridesLeft(dates, now: base) == 10)
    }

    @Test func neverGoesBelowZero() {
        #expect(FareCap.ridesLeft(Array(repeating: base, count: 15), now: base) == 0)
    }

    @Test func onlyLocalFareTripsCount() {
        #expect(FareCap.counts(route(leg(.subway, line: "1"))))
        #expect(!FareCap.counts(route(leg(.bus, line: "BM1"))))
        #expect(!FareCap.counts(route(leg(.train))))
        #expect(!FareCap.counts(route(leg(.walk))))
    }
}
