import Foundation

/// Numbers, times and names in the chat's language. Place, stop and line names are never changed.
struct ChatVoice {
    var language: ChatLanguage
    var calendar = Calendar.current

    func say(_ english: String, _ bengali: String) -> String {
        language == .english ? english : bengali
    }

    func digits(_ text: String) -> String {
        guard language == .bengali else { return text }
        return String(text.map { character in
            guard character.isASCII, let value = character.wholeNumberValue else { return character }
            return Array("০১২৩৪৫৬৭৮৯")[value]
        })
    }

    func minutes(_ seconds: TimeInterval) -> String {
        guard language == .bengali else { return Format.minutes(seconds) }
        let total = max(1, Int((seconds / 60).rounded()))
        return digits(total < 60 ? "\(total) মিনিট" : "\(total / 60) ঘণ্টা \(total % 60) মিনিট")
    }

    func time(_ date: Date) -> String {
        guard language == .bengali else { return Format.time(date) }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let period = switch hour {
        case 4 ..< 12: "সকাল"
        case 12 ..< 15: "দুপুর"
        case 15 ..< 18: "বিকেল"
        case 18 ..< 20: "সন্ধ্যা"
        default: "রাত"
        }
        let clock = String(format: "%d:%02d", hour % 12 == 0 ? 12 : hour % 12, parts.minute ?? 0)
        return "\(period) \(digits(clock))"
    }

    func price(_ price: PriceEstimate) -> String {
        guard language == .bengali else { return Format.price(price) }
        if price.high == 0 { return price.missingFare ? "ভাড়ার তথ্য নেই" : "ফ্রি" }
        let extra = price.missingFare ? " + অন্য ভাড়া (অজানা)" : ""
        if price.low == price.high { return "$" + digits(String(format: "%.2f", price.low)) + extra }
        return "আনুমানিক $" + digits(String(format: "%.0f–%.0f", price.low, price.high)) + extra
    }

    func co2(_ co2: CO2Estimate) -> String {
        guard language == .bengali else { return Format.co2(co2) }
        if co2.hasUnknown, co2.kg == 0 { return "CO2-এর তথ্য নেই" }
        return digits(String(format: "%.1f", co2.kg)) + " কেজি CO2" + (co2.hasUnknown ? " + অজানা অংশ" : "")
    }

    func distance(_ meters: Double) -> String {
        guard language == .bengali else { return Format.distance(meters) }
        return digits(String(format: "%.1f", Emissions.miles(meters))) + " মাইল"
    }

    private static let bengaliModes: [LegMode: String] = [
        .walk: "হাঁটা", .car: "রাইড", .bike: "সাইকেল", .bikeshare: "বাইক শেয়ার", .scooter: "স্কুটার",
        .bus: "বাস", .subway: "সাবওয়ে", .train: "ট্রেন", .intercity: "ইন্টারসিটি ট্রেন", .tram: "ট্রাম",
        .ferry: "ফেরি",
    ]

    func line(_ leg: Leg) -> String {
        guard language == .bengali else { return leg.title }
        let kind = Self.bengaliModes[leg.mode] ?? "ট্রানজিট"
        return leg.lineName.map { "\(kind) \($0)" } ?? kind
    }

    func name(_ text: String) -> String {
        if text.isEmpty { return say("the stop", "স্টপ") }
        return text == "Current location" ? say("your current location", "আপনার বর্তমান অবস্থান") : text
    }

    /// The planner's error sentences, which are written in English.
    func problem(_ text: String) -> String {
        guard language == .bengali else { return text }
        let known: [(PlanError, String)] = [
            (.offline, "আপনি অফলাইনে আছেন।"),
            (.notConfigured, "ব্যাকএন্ডে ট্রানজিট চালু করা হয়নি।"),
            (.rateLimited, "অনেকবার খোঁজা হয়েছে। এক মিনিট পরে আবার চেষ্টা করুন।"),
            (.busy, "ট্রানজিট সার্ভিস এখন ব্যস্ত। একটু পরে চেষ্টা করুন।"),
            (.badResponse, "ট্রানজিট সার্ভিসের উত্তর পড়া যায়নি।"),
        ]
        if let match = known.first(where: { $0.0.message == text }) { return match.1 }
        if text.contains("100 miles") { return "জায়গা দুটো ১০০ মাইলের বেশি দূরে। Legwise শুধু শহরের ভেতরের ট্রিপ দেখায়।" }
        return "ট্রানজিট রুট আনা যায়নি। (\(text))"
    }
}
