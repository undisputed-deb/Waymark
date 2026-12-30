import SwiftData
import SwiftUI

/// "Miss this one?": only built when the planner really returned a later run.
struct MissedSection: View {
    let title: String
    let run: NextDeparture

    var body: some View {
        Section("Miss this one?") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Next \(title) leaves \(Format.time(run.departure))")
                    .font(.headline)
                Text("You'd arrive \(Format.time(run.arrival))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                DepartureBadge(realtime: run.realtime)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("next-departure")
        }
        .listRowBackground(Theme.surface)
    }
}

/// Service alerts and elevator outages for an MTA route. A failure stays a footnote.
struct StatusSection: View {
    let query: RouteStatusQuery
    let service: RouteService
    @State private var result: Result<ServiceStatus, any Error>?

    var body: some View {
        Section("Before you go") {
            switch result {
            case nil:
                ProgressView("Checking alerts and elevators")
            case .failure:
                VStack(alignment: .leading) {
                    Text("Couldn't check alerts and elevators right now.")
                        .font(.footnote)
                        .foregroundStyle(Theme.ink2)
                    Button("Try again") { Task { await load() } }
                        .font(.footnote)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                }
            case let .success(status):
                alerts(status.alerts)
                if !query.stations.isEmpty { elevators(query.outages(in: status.elevators)) }
            }
        }
        .listRowBackground(Theme.surface)
        .task { if result == nil { await load() } }
    }

    private func load() async {
        result = nil
        do {
            result = try await .success(service.status(query.lines))
        } catch {
            result = .failure(error)
        }
    }

    @ViewBuilder private func alerts(_ alerts: [ServiceStatus.Alert]) -> some View {
        if alerts.isEmpty {
            Label("No service alerts reported for \(query.lines.formatted())", systemImage: "checkmark.circle")
                .font(.subheadline)
        } else {
            ForEach(Array(alerts.prefix(2).enumerated()), id: \.offset) { _, alert in row(alert) }
            if alerts.count > 2 {
                DisclosureGroup("\(alerts.count - 2) more alerts") {
                    ForEach(Array(alerts.dropFirst(2).enumerated()), id: \.offset) { _, alert in row(alert) }
                }
                .font(.subheadline)
            }
        }
    }

    private func row(_ alert: ServiceStatus.Alert) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("Alert: \(alert.line)").font(.subheadline.weight(.semibold))
                Text(alert.text).font(.subheadline)
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func elevators(_ outages: [ServiceStatus.Elevator]) -> some View {
        if outages.isEmpty {
            Label("No outage reported at these stations", systemImage: "arrow.up.arrow.down.square")
                .font(.subheadline)
        } else {
            ForEach(Array(outages.enumerated()), id: \.offset) { _, outage in
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Elevator out at \(outage.station)").font(.subheadline.weight(.semibold))
                        Text("\(outage.equipment): \(outage.serving)").font(.footnote)
                        if let back = outage.estimatedReturn {
                            Text("Expected back \(back)").font(.footnote).foregroundStyle(Theme.ink2)
                        }
                    }
                } icon: {
                    Image(systemName: "arrow.up.arrow.down.square.fill").foregroundStyle(Theme.warn)
                }
                .accessibilityElement(children: .combine)
            }
        }
        Text("Checks reported elevator outages only. Not every station has an elevator.")
            .font(.footnote)
            .foregroundStyle(Theme.ink2)
    }
}

/// Counts trips the user marks as taken against the weekly cap.
struct FareCapSection: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PaidTrip.date, order: .reverse) private var trips: [PaidTrip]

    var body: some View {
        let dates = trips.map(\.date)
        let taken = FareCap.ridesTaken(dates)
        let left = FareCap.ridesLeft(dates)
        Section("Weekly fare cap") {
            VStack(alignment: .leading, spacing: 8) {
                Text(left == 0 ? "Cap reached: rides should be free now" : "\(left) paid rides until free rides")
                    .font(.headline)
                    .accessibilityIdentifier("rides-left")
                ProgressView(value: Double(min(taken, FareCap.paidRides)), total: Double(FareCap.paidRides))
                    .tint(Theme.eco)
                    .accessibilityLabel("\(taken) of \(FareCap.paidRides) paid rides used")
                Text("\(Format.dollars(FareCap.amount)) cap over 7 days, subway and local bus. "
                    + "Counts only trips you mark here, with the same card or phone.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink2)
            }
            Button {
                context.insert(PaidTrip(date: .now))
                try? context.save()
            } label: {
                Label("I took this trip", systemImage: "plus.circle")
            }
            if taken > 0, let last = trips.first {
                Button {
                    context.delete(last)
                    try? context.save()
                } label: {
                    Label("Undo last trip", systemImage: "arrow.uturn.backward")
                }
            }
        }
        .listRowBackground(Theme.surface)
    }
}
