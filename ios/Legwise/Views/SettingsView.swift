import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage("defaultSort") private var defaultSort = SortKey.time.rawValue
    @AppStorage("preferredRide") private var preferred = RideProvider.uber.rawValue
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @State private var showCO2 = false
    @State private var clearFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Default sort", selection: $defaultSort) {
                    ForEach(SortKey.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Preferred ride app", selection: $preferred) {
                    ForEach(RideProvider.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                Section {
                    Button("Clear recent places", role: .destructive, action: clearRecents)
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Button("Location permission") { openURL(url) }
                    }
                    Button("How we calculate CO2") { showCO2 = true }
                }
                Section("Data") {
                    if let url = URL(string: "https://transitous.org/sources/") {
                        Link("Transit data: Transitous and OpenStreetMap contributors", destination: url)
                    }
                }
                Section("Privacy") {
                    Text("Saved and recent places stay on this phone. To plan a trip, its start and end are sent "
                        + "to Apple Maps and to the Legwise backend, which asks the transit planner.")
                }
                LabeledContent(
                    "Version",
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
                )
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showCO2) { CO2InfoView() }
            .alert("Couldn't clear recent places.", isPresented: $clearFailed) {}
        }
    }

    private func clearRecents() {
        let recent = PlaceKind.recent.rawValue
        do {
            try context.delete(model: SavedPlace.self, where: #Predicate { $0.kindRaw == recent })
            try context.save()
        } catch {
            clearFailed = true
        }
    }
}
