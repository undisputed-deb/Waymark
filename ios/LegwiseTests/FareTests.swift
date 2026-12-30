import Foundation
@testable import Legwise
import Testing

struct FareTests {
    private func leg(_ mode: LegMode, _ line: String, agency: String) -> Leg {
        let stop = Stop(name: "A", lat: 40.75, lon: -73.98)
        return Leg(
            mode: mode, lineName: line, agency: agency, from: stop, to: stop,
            startTime: .now, endTime: .now, distanceMeters: 1000
        )
    }

    @Test func subwayPlusBusIsOneFare() {
        let price = PriceEstimate.forLegs([
            leg(.subway, "1", agency: "MTA New York City Transit"),
            leg(.bus, "M4", agency: "MTA New York City Transit"),
        ])
        #expect(price == PriceEstimate(low: 3, high: 3, missingFare: false))
    }

    @Test func expressBusCostsMore() {
        let price = PriceEstimate.forLegs([leg(.bus, "BM1", agency: "MTA Bus Company")])
        #expect(price.low == 7.25)
    }

    @Test func otherRailroadsStayUnknown() {
        let price = PriceEstimate.forLegs([leg(.train, "Hudson", agency: "Metro-North Railroad")])
        #expect(price.missingFare)
        #expect(price.high == 0)
    }
}
