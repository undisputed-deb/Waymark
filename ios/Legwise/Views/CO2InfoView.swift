import SwiftUI

struct CO2InfoView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("For each part of a trip we multiply its distance by a factor for that way of travelling, "
                        + "then add the parts up. These are estimates.")
                }
                Section("Kilograms of CO2 per mile") {
                    row("Walk, own bike", value: 0)
                    row("Bus, per passenger", value: Emissions.busPerPassengerMile)
                    row("Subway and tram, per passenger", value: Emissions.transitRailPerPassengerMile)
                    row("Commuter rail, per passenger", value: Emissions.commuterRailPerPassengerMile)
                    row("Intercity rail, per passenger", value: Emissions.intercityRailPerPassengerMile)
                    row("Driving alone", value: Emissions.carPerVehicleMile)
                    row("Rideshare, per trip", value: Emissions.ridesharePerTripMile)
                }
                Section("Assumptions") {
                    Text("Transit figures are US national averages for direct emissions. Your city may differ, "
                        + "and other government studies give different bus values.")
                    Text("The rideshare number is our own calculation: a gasoline car (0.297) divided by the share "
                        + "of miles with a passenger (58%, from UCS 2020).")
                    Text("Walking and your own bike count as zero; food and manufacturing are left out.")
                    Text(
                        "We have no reliable figure for shared bikes, shared scooters or ferries, so we don't invent one."
                    )
                }
                Section("Sources") {
                    link("EPA GHG Emission Factors Hub 2025, Table 10", Emissions.sourceURL)
                    link("Union of Concerned Scientists, ride-hailing (2020)", Emissions.rideshareSourceURL)
                }
            }
            .navigationTitle("How we calculate CO2")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func row(_ title: String, value: Double) -> some View {
        LabeledContent(title, value: value.formatted(.number.precision(.fractionLength(0 ... 3))))
    }

    @ViewBuilder private func link(_ title: String, _ address: String) -> some View {
        if let url = URL(string: address) { Link(title, destination: url) }
    }
}
