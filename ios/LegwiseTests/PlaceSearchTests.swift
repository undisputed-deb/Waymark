import CoreLocation
@testable import Legwise
import Testing

struct PlaceSearchTests {
    private let bronx = Place(name: "Home", subtitle: "", lat: 40.834, lon: -73.857)

    @Test func rejectsOtherCountries() {
        let tongi = CLLocationCoordinate2D(latitude: 23.89, longitude: 90.40)
        #expect(!PlaceSearch.isUsable(country: "BD", at: tongi, near: bronx))
        #expect(!PlaceSearch.isUsable(country: "BD", at: tongi, near: nil))
    }

    @Test func rejectsFarAwayUSPlaces() {
        let california = CLLocationCoordinate2D(latitude: 37.33, longitude: -122.03)
        #expect(!PlaceSearch.isUsable(country: "US", at: california, near: bronx))
    }

    @Test func acceptsNearbyPlaces() {
        let queens = CLLocationCoordinate2D(latitude: 40.747, longitude: -73.891)
        #expect(PlaceSearch.isUsable(country: "US", at: queens, near: bronx))
    }
}
