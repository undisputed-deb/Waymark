import Foundation
import SwiftData

/// A fare-bearing trip the user marked as taken.
@Model
final class PaidTrip {
    var date: Date

    init(date: Date) {
        self.date = date
    }
}
