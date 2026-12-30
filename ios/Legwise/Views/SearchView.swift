import MapKit
import SwiftData
import SwiftUI

struct SearchView: View {
    let title: String
    let offersCurrentLocation: Bool
    let onPick: (Place?) -> Void
    @Query(sort: \SavedPlace.date, order: .reverse) private var saved: [SavedPlace]
    @State private var model = SearchModel()
    @State private var query = ""
    @State private var resolveFailed = false
    @State private var saveFailed = false
    @State private var resolving: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    if offersCurrentLocation {
                        Button {
                            pick(nil)
                        } label: {
                            Label("Current location", systemImage: "location.fill")
                        }
                    }
                    ForEach(saved) { item in
                        row(item.place, symbol: item.kind.symbol)
                    }
                } else {
                    suggestions
                }
            }
            .themedList()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Place or address")
            .autocorrectionDisabled()
            .onChange(of: query) { _, text in
                resolveFailed = false
                model.update(text)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if model.isSearching { ProgressView() }
                }
            }
            .onDisappear { resolving?.cancel() }
            .alert("Couldn't save that place.", isPresented: $saveFailed) {}
        }
    }

    @ViewBuilder private var suggestions: some View {
        if model.failed || resolveFailed {
            Label("Search isn't responding.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(Theme.warn)
            Button("Retry") {
                resolveFailed = false
                model.retry(query)
            }
        }
        if model.suggestions.isEmpty, !model.isSearching, !model.failed {
            Text("No places match \u{201C}\(query)\u{201D}. Try a street address.")
        }
        ForEach(model.suggestions, id: \.self) { suggestion in
            Button {
                resolve(suggestion) { pick($0) }
            } label: {
                VStack(alignment: .leading) {
                    Text(suggestion.title).foregroundStyle(Theme.ink)
                    Text(suggestion.subtitle).font(.subheadline).foregroundStyle(Theme.ink2)
                }
            }
            .contextMenu {
                ForEach([PlaceKind.home, .work, .favorite], id: \.self) { kind in
                    Button("Save as \(kind.title)", systemImage: kind.symbol) {
                        resolve(suggestion) { place in
                            do {
                                try PlaceStore.save(place, as: kind, in: context)
                            } catch {
                                saveFailed = true
                            }
                        }
                    }
                }
            }
        }
    }

    /// One lookup at a time; a cancelled one does nothing.
    private func resolve(_ suggestion: MKLocalSearchCompletion, then use: @escaping (Place) -> Void) {
        resolving?.cancel()
        resolving = Task {
            let place = await model.resolve(suggestion)
            guard !Task.isCancelled else { return }
            if let place { use(place) } else { resolveFailed = true }
        }
    }

    private func row(_ place: Place, symbol: String) -> some View {
        Button {
            pick(place)
        } label: {
            Label {
                VStack(alignment: .leading) {
                    Text(place.name).foregroundStyle(Theme.ink)
                    if !place.subtitle.isEmpty {
                        Text(place.subtitle).font(.subheadline).foregroundStyle(Theme.ink2)
                    }
                }
            } icon: {
                Image(systemName: symbol)
            }
        }
    }

    private func pick(_ place: Place?) {
        onPick(place)
        dismiss()
    }
}

extension PlaceKind {
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .work: "briefcase.fill"
        case .favorite: "star.fill"
        case .recent: "clock"
        }
    }

    var title: String {
        rawValue.capitalized
    }
}
