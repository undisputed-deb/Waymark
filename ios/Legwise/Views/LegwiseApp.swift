import SwiftData
import SwiftUI

@main
struct LegwiseApp: App {
    private let container: ModelContainer?
    private let service: RouteService
    @State private var network = NetworkModel()

    init() {
        var service = RouteService.live
        var inMemory = false
        #if DEBUG
            if SampleData.isOn {
                service = SampleData.service
                inMemory = true
            }
        #endif
        self.service = service

        // If the on-disk store is unreadable, run with a temporary one instead of crashing.
        let disk = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        let memory = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = (try? ModelContainer(for: SavedPlace.self, PaidTrip.self, configurations: disk))
            ?? (try? ModelContainer(for: SavedPlace.self, PaidTrip.self, configurations: memory))
        self.container = container

        #if DEBUG
            if inMemory, let context = container?.mainContext {
                try? PlaceStore.save(SampleData.home, as: .home, in: context)
                try? PlaceStore.save(SampleData.work, as: .work, in: context)
            }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                TabView {
                    PlanView(service: service, network: network)
                        .tabItem { Label("Plan", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                    ChatView(service: service)
                        .tabItem { Label("Ask", systemImage: "bubble.left.and.text.bubble.right") }
                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape") }
                }
                .tint(Theme.accent)
                #if DEBUG
                    .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("-darkMode") ? .dark : nil)
                #endif
                    .modelContainer(container)
            } else {
                ContentUnavailableView("Legwise couldn't start", systemImage: "externaldrive.badge.xmark")
            }
        }
    }
}
