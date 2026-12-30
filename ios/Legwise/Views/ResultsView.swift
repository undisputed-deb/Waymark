import SwiftUI

struct Trip: Hashable {
    var from: Place
    var to: Place
}

/// The three ways to travel, shown as tabs like a maps app.
enum TravelWay: String, CaseIterable {
    case transit = "Transit"
    case ride = "Ride"
    case walk = "Walk"

    func includes(_ route: Route) -> Bool {
        let walkOnly = route.legs.allSatisfy { $0.mode == .walk }
        return switch self {
        case .transit: route.usesTransit && !route.usesRideshare
        case .ride: route.usesRideshare
        case .walk: walkOnly
        }
    }
}

struct ResultsView: View {
    let trip: Trip
    @State private var model: ResultsModel
    private let service: RouteService
    @State private var showFilter = false
    @State private var showCO2 = false
    @State private var way = TravelWay.transit

    init(trip: Trip, service: RouteService, sort: SortKey) {
        self.trip = trip
        self.service = service
        _model = State(initialValue: ResultsModel(service: service, sort: sort))
    }

    var body: some View {
        List {
            Section {
                Label(trip.from.name, systemImage: "circle")
                Label(trip.to.name, systemImage: "mappin.circle.fill")
            }
            .listRowBackground(Theme.surface)
            content
        }
        .themedList()
        .navigationTitle("Routes")
        .navigationDestination(for: Route.self) { RouteDetailView(route: $0, trip: trip, service: service) }
        .toolbar { toolbar }
        .sheet(isPresented: $showFilter) { FilterView(filter: $model.filter) }
        .sheet(isPresented: $showCO2) { CO2InfoView() }
        // Only the first time, so coming back from a route keeps the list.
        .task { if model.phase == .loading { await model.load(from: trip.from, to: trip.to) } }
        .refreshable { await model.load(from: trip.from, to: trip.to) }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .loading:
            Section("Finding routes") {
                ForEach(0 ..< 3, id: \.self) { _ in
                    VStack(alignment: .leading) {
                        Text("10:00 PM").font(.title)
                        Text("Placeholder route ribbon and price")
                    }
                }
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
            }
            .listRowBackground(Theme.surface)
        case let .failed(message):
            unavailable("Couldn't get routes", message: message, button: "Retry") {
                Task { await model.load(from: trip.from, to: trip.to) }
            }
        case .loaded:
            loaded
        }
    }

    @ViewBuilder private var loaded: some View {
        if let problem = model.transitProblem {
            Section {
                Label("Transit routes unavailable. \(problem)", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Theme.warn)
                Button("Retry") { Task { await model.load(from: trip.from, to: trip.to) } }
            }
            .listRowBackground(Theme.surface)
        }
        let all = model.visible
        if let tradeOff = TradeOff(routes: all) { TradeOffSection(tradeOff: tradeOff) }
        Picker("Way to travel", selection: $way) {
            ForEach(TravelWay.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .listRowBackground(Color.clear)
        let routes = all.filter(way.includes)
        if routes.isEmpty {
            unavailable(
                "No routes here",
                message: !model.routes
                    .contains(where: way.includes) ? "No \(way.rawValue.lowercased()) route for this trip." :
                    "Your filters hide every route.",
                button: model.filter.activeCount > 0 ? "Reset filters" : nil
            ) { model.filter = RouteFilter() }
        } else {
            let winners: [(String, Route.ID?)] = [
                ("Fastest", all.winner(.time)),
                ("Cheapest", all.winner(.price)),
                ("Lowest CO2", all.winner(.emissions)),
            ]
            Section {
                ForEach(routes) { route in
                    NavigationLink(value: route) {
                        RouteRow(route: route, tags: winners.filter { $0.1 == route.id }.map(\.0))
                    }
                    .accessibilityIdentifier(route.usesRideshare && route.usesTransit ? "route-mixed" : "route")
                }
            } footer: {
                footer
            }
            .listRowBackground(Theme.surface)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ride prices are our estimates, not Uber or Lyft quotes.")
            Button("How we calculate CO2") { showCO2 = true }
            if let attribution = model.attribution, let url = attribution.link {
                Link(attribution.text, destination: url)
            }
        }
        .font(.footnote)
    }

    private func unavailable(
        _ title: String, message: String, button: String?, action: @escaping () -> Void
    ) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "map")
        } description: {
            Text(message)
        } actions: {
            if let button { Button(button, action: action) }
        }
        .listRowBackground(Color.clear)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Picker("Sort", selection: $model.sort) {
                    ForEach(SortKey.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                Label("Sort routes", systemImage: "arrow.up.arrow.down")
            }
            Button {
                showFilter = true
            } label: {
                Label(
                    model.filter.activeCount == 0
                        ? "Filter routes" : "Filter routes, \(model.filter.activeCount) active",
                    systemImage: model.filter.activeCount == 0
                        ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill"
                )
            }
        }
    }
}

struct FilterView: View {
    @Binding var filter: RouteFilter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Modes") {
                    ForEach(LegMode.allCases.filter { $0 != .walk && $0 != .other }, id: \.self) { mode in
                        Toggle(isOn: Binding(
                            get: { !filter.excluded.contains(mode) },
                            set: { isOn in
                                if isOn { filter.excluded.remove(mode) } else { filter.excluded.insert(mode) }
                            }
                        )) {
                            Label(mode.label, systemImage: mode.symbol)
                        }
                    }
                }
                Picker("Most walking", selection: $filter.maxWalkMinutes) {
                    Text("Any").tag(Int?.none)
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0) min").tag(Int?.some($0)) }
                }
            }
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Reset") { filter = RouteFilter() } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
