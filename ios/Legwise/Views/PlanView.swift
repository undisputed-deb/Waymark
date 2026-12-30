import SwiftData
import SwiftUI

struct PlanView: View {
    enum Field: Identifiable {
        case from, to, home, work

        var id: Self {
            self
        }

        var title: String {
            switch self {
            case .from: "Start"
            case .to: "Destination"
            case .home: "Set Home"
            case .work: "Set Work"
            }
        }
    }

    let service: RouteService
    let network: NetworkModel
    @Query(sort: \SavedPlace.date, order: .reverse) private var saved: [SavedPlace]
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @AppStorage("defaultSort") private var defaultSort = SortKey.time.rawValue
    @State private var location = LocationModel()
    /// nil means "current location".
    @State private var origin: Place?
    @State private var destination: Place?
    @State private var field: Field?
    @State private var path = NavigationPath()
    @State private var locating = false
    @State private var locationFailed = false
    @State private var saveFailed = false
    @State private var going: Task<Void, Never>?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if network.isOffline {
                    Label("You're offline. Saved places still work.", systemImage: "wifi.slash")
                        .foregroundStyle(Theme.warn)
                }
                endpoints
                locationProblem
                shortcuts
                places
            }
            .themedList()
            .navigationTitle("Plan")
            .navigationDestination(for: Trip.self) { trip in
                ResultsView(trip: trip, service: service, sort: SortKey(rawValue: defaultSort) ?? .time)
            }
            .sheet(item: $field) { field in
                SearchView(title: field.title, offersCurrentLocation: field != .to) { picked($0, for: field) }
            }
            .alert("Couldn't save that place.", isPresented: $saveFailed) {}
        }
    }

    private var endpoints: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    fieldButton("From", value: origin?.name ?? "Current location", field: .from)
                    Divider()
                    fieldButton("To", value: destination?.name ?? "Where to?", field: .to)
                }
                Button {
                    guard let destination else { return }
                    self.destination = origin
                    origin = destination
                } label: {
                    Image(systemName: "arrow.up.arrow.down").frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .disabled(destination == nil)
                .accessibilityLabel("Swap start and destination")
                .sensoryFeedback(.impact, trigger: origin)
            }
            Button {
                if let destination { go(to: destination) } else { field = .to }
            } label: {
                HStack {
                    Text("Find routes").font(.headline)
                    if locating { ProgressView() }
                }
                .frame(maxWidth: .infinity, minHeight: 32)
                .foregroundStyle(Theme.surface)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.ink)
            .disabled(locating)
        }
        .listRowBackground(Theme.surface)
    }

    private func fieldButton(_ label: String, value: String, field: Field) -> some View {
        Button {
            self.field = field
        } label: {
            VStack(alignment: .leading) {
                Text(label).font(.subheadline).foregroundStyle(Theme.ink2)
                Text(value).font(.body).foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("field-\(label)")
    }

    @ViewBuilder private var locationProblem: some View {
        if locationFailed {
            Section {
                Text(location.isDenied
                    ? "Location is off. Type a start address, or allow location in Settings."
                    : "Couldn't find your location. Type a start address.")
                Button("Type a start address") { field = .from }
                if location.isDenied, let url = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open Settings") { openURL(url) }
                }
            }
            .listRowBackground(Theme.surface)
        }
    }

    private var shortcuts: some View {
        Section {
            shortcut(.home, field: .home)
            shortcut(.work, field: .work)
        }
        .listRowBackground(Theme.surface)
    }

    private func shortcut(_ kind: PlaceKind, field: Field) -> some View {
        let item = saved.first { $0.kind == kind }
        return Button {
            if let item { go(to: item.place) } else { self.field = field }
        } label: {
            Label {
                VStack(alignment: .leading) {
                    Text(item == nil ? "Add \(kind.title)" : kind.title).foregroundStyle(Theme.ink)
                    if let item { Text(item.name).font(.subheadline).foregroundStyle(Theme.ink2) }
                }
            } icon: {
                Image(systemName: kind.symbol)
            }
        }
        .accessibilityIdentifier("shortcut-\(kind.rawValue)")
        .swipeActions {
            if let item { Button("Remove", role: .destructive) { context.delete(item) } }
        }
    }

    @ViewBuilder private var places: some View {
        section("Saved", saved.filter { $0.kind == .favorite })
        section("Recent", saved.filter { $0.kind == .recent })
        if saved.isEmpty {
            Text("Search for a place to start. Save Home and Work for one-tap trips.")
                .foregroundStyle(Theme.ink2)
                .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [SavedPlace]) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(items) { item in
                    Button {
                        go(to: item.place)
                    } label: {
                        Label(item.name, systemImage: item.kind.symbol).foregroundStyle(Theme.ink)
                    }
                }
                .onDelete { offsets in offsets.map { items[$0] }.forEach(context.delete) }
            }
            .listRowBackground(Theme.surface)
        }
    }

    private func picked(_ place: Place?, for field: Field) {
        switch field {
        case .from:
            origin = place
            locationFailed = false
        case .to:
            guard let place else { return }
            destination = place
            go(to: place)
        case .home, .work:
            Task {
                var target = place
                if target == nil { target = await currentLocation() }
                if var target {
                    if target.name == "Current location" { target.name = "My \(field == .home ? "home" : "work")" }
                    save(target, as: field == .home ? .home : .work)
                }
            }
        }
    }

    private func go(to target: Place) {
        destination = target
        going?.cancel()
        going = Task {
            var start = origin
            if start == nil {
                let found = await currentLocation()
                // The start may have been typed while we were waiting.
                start = origin ?? found
            }
            guard !Task.isCancelled, let start else { return }
            save(target, as: .recent)
            // Replace, don't append, so a double tap can't push the screen twice.
            path = NavigationPath([Trip(from: start, to: target)])
        }
    }

    private func currentLocation() async -> Place? {
        #if DEBUG
            if SampleData.isOn { return SampleData.origin }
        #endif
        locating = true
        defer { locating = false }
        let place = await location.current()
        locationFailed = place == nil
        return place
    }

    private func save(_ place: Place, as kind: PlaceKind) {
        do {
            try PlaceStore.save(place, as: kind, in: context)
        } catch {
            saveFailed = true
        }
    }
}
