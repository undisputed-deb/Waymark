import MapKit
import SwiftUI

struct RouteDetailView: View {
    let route: Route
    let trip: Trip
    let service: RouteService
    @State private var camera = MapCameraPosition.automatic
    @State private var showCO2 = false
    @State private var missed: (title: String, run: NextDeparture)?
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("preferredRide") private var preferred = RideProvider.uber.rawValue

    var body: some View {
        ScrollViewReader { scroll in
            List {
                // The map scrolls with the page, so the steps get the whole screen.
                Section {
                    map.frame(height: 280).listRowInsets(EdgeInsets())
                }
                .id(Self.mapID)
                summary
                if let missed { MissedSection(title: missed.title, run: missed.run) }
                let query = RouteStatusQuery(route: route)
                if !query.lines.isEmpty { StatusSection(query: query, service: service) }
                Section("Steps") {
                    ForEach(Array(route.legs.enumerated()), id: \.offset) { _, leg in
                        step(leg) { scroll.scrollTo(Self.mapID, anchor: .top) }
                    }
                }
                .listRowBackground(Theme.surface)
                if FareCap.counts(route) { FareCapSection() }
            }
            .themedList()
            .task { await findNextDeparture() }
        }
        .navigationTitle("Arrive \(Format.time(route.arrival))")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCO2) { CO2InfoView() }
    }

    /// Says nothing when the planner can't be reached or offers no later run.
    private func findNextDeparture() async {
        guard missed == nil, let ask = NextDeparture.question(for: route),
              let response = try? await service.transit(ask.leg.from.place, trip.to, ask.time),
              let run = NextDeparture.find(after: ask.leg, in: response.itineraries)
        else { return }
        missed = (ask.leg.title, run)
    }

    private var map: some View {
        Map(position: $camera) {
            ForEach(Array(route.legs.enumerated()), id: \.offset) { _, leg in
                MapPolyline(coordinates: coordinates(leg))
                    .stroke(
                        Theme.mode(leg.mode),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: leg.mode == .walk ? [2, 8] : [])
                    )
                if leg.mode != .walk {
                    Marker(
                        leg.mode == .car ? "Pickup" : "Board \(leg.title) at \(name(leg.from))",
                        systemImage: leg.symbol,
                        coordinate: leg.from.coordinate
                    )
                    .tint(Theme.mode(leg.mode))
                }
            }
            Marker(trip.to.name, systemImage: "flag.fill", coordinate: trip.to.coordinate)
        }
    }

    /// Falls back to a straight line between the stops when geometry is missing or bad.
    private func coordinates(_ leg: Leg) -> [CLLocationCoordinate2D] {
        let points = leg.geometry.map { Polyline.decode($0.points, precision: $0.precision) } ?? []
        return points.count > 1 ? points : [leg.from.coordinate, leg.to.coordinate]
    }

    private var summary: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                if route.isCancelled {
                    Label("Cancelled", systemImage: "xmark.octagon")
                        .font(.headline)
                        .foregroundStyle(Theme.warn)
                }
                Text("\(Format.minutes(route.duration)) · \(Format.price(route.price))")
                    .font(.headline)
                Text(Format.co2(route.co2))
                if let percent = Emissions.percentLessThanDriving(route.co2, meters: route.directMeters) {
                    Text("\(percent)% less than driving alone").foregroundStyle(Theme.eco)
                }
                Button("How we calculate CO2") { showCO2 = true }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
            }
        }
        .listRowBackground(Theme.surface)
    }

    private static let mapID = "map"

    private func step(_ leg: Leg, showMap: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1)) {
                    camera = .rect(rect(coordinates(leg)))
                    showMap()
                }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: leg.symbol)
                        .foregroundStyle(Theme.onMode)
                        .frame(width: 32, height: 32)
                        .background(Theme.mode(leg.mode), in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(instruction(leg)).font(.headline).foregroundStyle(Theme.ink)
                        Text("\(Format.time(leg.startTime)) · \(Format.minutes(leg.duration)) · "
                            + Format.distance(leg.distanceMeters))
                            .font(.subheadline).foregroundStyle(Theme.ink2)
                        if let detail = detail(leg) {
                            Text(detail).font(.subheadline).foregroundStyle(Theme.ink2)
                        }
                        if leg.mode.isTransit { DepartureBadge(realtime: leg.realtime) }
                        if leg.isCancelled {
                            Label("Cancelled", systemImage: "xmark.octagon").foregroundStyle(Theme.warn)
                        }
                    }
                    .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.borderless)
            .accessibilityHint("Zooms the map to this step")

            if !leg.stops.isEmpty {
                DisclosureGroup("\(leg.stops.count) stops in between") {
                    ForEach(Array(leg.stops.enumerated()), id: \.offset) { _, stop in Text(stop.name) }
                }
                .font(.subheadline)
            }
            if leg.mode == .car { rideActions(leg) }
        }
    }

    private func rideActions(_ leg: Leg) -> some View {
        let price = RideEstimate.range(meters: leg.distanceMeters, seconds: leg.duration)
        let providers = RideProvider.allCases.sorted { first, _ in first.rawValue == preferred }
        return VStack(alignment: .leading, spacing: 8) {
            Text(Format.price(price)).font(.title3.weight(.semibold))
            Text("Our estimate from distance and time. Not an Uber or Lyft quote. "
                + "Surge, tolls and airport fees not included.")
                .font(.footnote).foregroundStyle(Theme.ink2)
            ForEach(providers) { provider in
                Button {
                    openURL.ride(provider, leg: leg)
                } label: {
                    Text("Open in \(provider.rawValue)")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func name(_ stop: Stop) -> String {
        stop.name.isEmpty ? "stop" : stop.name
    }

    private func instruction(_ leg: Leg) -> String {
        switch leg.mode {
        case .walk: "Walk to \(name(leg.to))"
        case .car: "Ride to \(name(leg.to))"
        default: "\(leg.title) from \(name(leg.from)) to \(name(leg.to))"
        }
    }

    private func detail(_ leg: Leg) -> String? {
        let parts = [
            leg.headsign.map { "Toward \($0)" },
            leg.from.track.map { "Platform \($0)" },
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func rect(_ points: [CLLocationCoordinate2D]) -> MKMapRect {
        let rect = points.reduce(MKMapRect.null) {
            $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 1, height: 1)))
        }
        return rect.insetBy(dx: -rect.width * 0.2 - 500, dy: -rect.height * 0.2 - 500)
    }
}

@MainActor
extension OpenURLAction {
    /// Opens the rideshare app, or its website when the app isn't installed.
    func ride(_ provider: RideProvider, leg: Leg) {
        var pickup = leg.from.place
        var dropoff = leg.to.place
        if pickup.name.isEmpty { pickup.name = "Pickup" }
        if dropoff.name.isEmpty { dropoff.name = "Drop-off" }
        guard let link = provider.link(from: pickup, to: dropoff) else { return }
        callAsFunction(link.app) { accepted in
            if !accepted, let web = link.web { callAsFunction(web) }
        }
    }
}
