import SwiftUI

/// Live vs Scheduled, told apart by word, icon and fill, not only color.
struct DepartureBadge: View {
    let realtime: Bool

    var body: some View {
        Label(realtime ? "Live" : "Scheduled", systemImage: realtime ? "dot.radiowaves.up.forward" : "clock")
            .labelStyle(.titleAndIcon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(realtime ? Theme.onMode : Theme.ink2)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background {
                if realtime {
                    Capsule().fill(Theme.eco)
                } else {
                    Capsule().strokeBorder(Theme.ink2, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(realtime ? "Live time" : "Scheduled time")
    }
}
