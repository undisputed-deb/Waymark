import Foundation

enum ChatLanguage: Equatable {
    case english, bengali
}

enum ChatIntent: Equatable {
    /// `from` nil means the current location.
    case trip(from: String?, to: String)
    case cost, duration, cheapest, fastest, walking, transit, ride, steps, nextDeparture, alerts, co2
    case greeting, thanks, help, language, unknown
}

// ponytail: keyword lists, not grammar. Add words here when a phrasing is missed.
/// Rule-based reading of one chat message, in English, Bengali or romanized Bangla.
enum ChatParser {
    static func parse(_ text: String, current: ChatLanguage) -> (language: ChatLanguage, intent: ChatIntent) {
        let words = words(text)
        return (language(words, current: current), intent(words))
    }

    static func words(_ text: String) -> [String] {
        text.lowercased()
            .split { $0.isWhitespace || "?!.,;:।\"'()".contains($0) }
            .map(String.init)
    }

    // MARK: Language

    private static let romanizedBangla: Set = [
        "ami", "amake", "amar", "jabo", "jete", "jaite", "jaibo", "koto", "taka", "bolo", "bolen", "theke", "kivabe",
        "kibhabe", "kothay", "dhonnobad", "kemon", "sasta", "shosta", "hete", "lagbe", "somoy", "khoroch", "porer",
        "kokhon", "ekhan", "bhai", "nomoshkar",
    ]
    private static let englishWords: Set = [
        "i", "the", "is", "it", "to", "how", "what", "much", "long", "does", "do", "can", "you", "me", "my", "show",
        "take", "want", "wanna", "go", "from", "please", "there", "will", "a", "an", "of", "are", "when", "which",
    ]

    private static func language(_ words: [String], current: ChatLanguage) -> ChatLanguage {
        let joined = words.joined(separator: " ")
        if words.contains("english") || joined.contains("ইংরেজি") || joined.contains("ইংলিশ") { return .english }
        if words.contains("bangla") || words.contains("bengali") { return .bengali }
        if joined.unicodeScalars.contains(where: { (0x0980 ... 0x09FF).contains($0.value) }) { return .bengali }
        if words.contains(where: romanizedBangla.contains) { return .bengali }
        // Bengali sticks: a place name or "uber?" doesn't switch back, a clear English sentence does.
        let isSentence = words.count >= 3 && words.filter(englishWords.contains).count >= 2
        return current == .bengali && !isSentence ? .bengali : .english
    }

    // MARK: Intent

    private static func intent(_ words: [String]) -> ChatIntent {
        if words.isEmpty { return .unknown }
        let languageWords: Set = [
            "bangla", "bengali", "english", "speak", "talk", "in", "please", "bolo", "bolen", "e", "te", "kotha",
            "reply", "answer", "বাংলা", "বাংলায়", "বাংলাতে", "ইংরেজি", "ইংরেজিতে", "ইংলিশ", "ইংলিশে",
            "বলো", "বলুন", "কথা", "switch", "to",
        ]
        if words.allSatisfy(languageWords.contains) { return .language }
        if let trip = trip(words) { return trip }
        return followUp(words)
    }

    /// Order matters: "how much is Uber" is about the ride, "how long to walk" about walking.
    /// Latin keys match whole words; Bengali keys also match inside a word, to allow endings.
    private static let followUps: [(ChatIntent, [String])] = [
        (.cheapest, ["cheapest", "cheaper", "sasta", "shosta", "kom khoroch", "সস্তা", "কম খরচ", "কম ভাড়া"]),
        (.fastest, ["fastest", "quickest", "faster", "druto", "taratari", "দ্রুত", "তাড়াতাড়ি"]),
        (.nextDeparture, ["next", "miss", "missed", "porer", "পরের"]),
        (.alerts, ["alert", "alerts", "delay", "delays", "elevator", "elevators", "lift", "অ্যালার্ট", "দেরি", "লিফট"]),
        (.co2, ["co2", "carbon", "emission", "emissions", "কার্বন", "পরিবেশ"]),
        (.ride, ["uber", "lyft", "ride", "rideshare", "cab", "taxi", "উবার", "ট্যাক্সি", "ক্যাব", "রাইড"]),
        (.walking, ["walk", "walking", "foot", "hete", "hatle", "হেঁটে", "হাঁট"]),
        (.cost, ["how much", "cost", "price", "fare", "expensive", "taka", "khoroch", "ভাড়া", "টাকা", "খরচ", "দাম"]),
        (.duration, ["how long", "time", "duration", "somoy", "koto khon", "সময়", "কতক্ষণ", "মিনিট"]),
        (.steps, ["step", "steps", "directions", "how do i get", "kivabe", "kibhabe", "কিভাবে", "কীভাবে", "ধাপ"]),
        (.transit, ["transit", "subway", "train", "bus", "metro", "public transport", "বাস", "ট্রেন", "সাবওয়ে"]),
        (.help, ["help", "what can you", "ki paro", "সাহায্য", "কি পারো", "কী পারো"]),
        (.thanks, ["thanks", "thank", "thx", "dhonnobad", "ধন্যবাদ"]),
    ]
    private static let greetings: Set = [
        "hi", "hello", "hey", "salam", "assalamualaikum", "nomoshkar", "kemon", "হ্যালো", "হাই", "নমস্কার", "সালাম",
        "আসসালামু", "কেমন",
    ]

    private static func followUp(_ words: [String]) -> ChatIntent {
        let padded = " " + words.joined(separator: " ") + " "
        let match = followUps.first { _, keys in
            keys.contains { key in
                key.unicodeScalars.first.map { $0.value > 127 } == true
                    ? padded.contains(key) : padded.contains(" \(key) ")
            }
        }
        if let match { return match.0 }
        return words.contains(where: greetings.contains) ? .greeting : .unknown
    }

    // MARK: Trips

    private static let banglaVerbs: Set = [
        "jabo", "jete", "jaite", "jaibo", "jawar", "যেতে", "যাবো", "যাব", "যাই", "যাওয়ার", "যাওয়া", "যাইতে",
    ]
    /// Words around a Bangla verb that are never part of a place name.
    private static let banglaFiller: Set = [
        "ami", "amake", "amar", "ekhon", "chai", "kivabe", "kibhabe", "koto", "taka", "lagbe", "lage", "hobe",
        "somoy", "khoroch", "sasta", "hete", "sekhane", "okhane", "bolo", "te", "e", "ki", "uber",
        "আমি", "আমাকে", "আমার", "এখন", "চাই", "কিভাবে", "কীভাবে", "কত", "টাকা", "লাগবে", "লাগে", "হবে", "সময়",
        "খরচ", "সস্তা", "হেঁটে", "সেখানে", "ওখানে", "বলো", "বলুন", "তে", "এ", "কি", "কী", "উবার", "করে", "জন্য",
    ]
    private static let here: Set = [
        "my current location", "current location", "my location", "here", "where i am", "ekhan", "amar location",
        "ekhan", "এখান", "আমার লোকেশন", "আমার বর্তমান অবস্থান", "বর্তমান অবস্থান", "আমার অবস্থান",
    ]

    private static func trip(_ words: [String]) -> ChatIntent? {
        if words.contains("theke") || words.contains("থেকে") || words.contains(where: banglaVerbs.contains) {
            return banglaTrip(words)
        }
        return englishTrip(words)
    }

    private static func banglaTrip(_ words: [String]) -> ChatIntent? {
        var rest = words[...]
        var origin: String?
        if let split = rest.firstIndex(where: { $0 == "theke" || $0 == "থেকে" }) {
            origin = place(rest[..<split].filter { !banglaFiller.contains($0) })
            rest = rest[(split + 1)...]
        }
        let verb = rest.firstIndex(where: banglaVerbs.contains) ?? rest.endIndex
        var target = rest[..<verb].filter { !banglaFiller.contains($0) }
        if target.isEmpty, verb < rest.endIndex {
            target = rest[(verb + 1)...].filter { !banglaFiller.contains($0) }
        }
        let name = target.joined(separator: " ")
        return name.isEmpty || here.contains(name) ? nil : .trip(from: origin, to: name)
    }

    private static let triggers = [
        "go to", "going to", "get to", "take me to", "directions to", "direction to", "route to", "head to",
        "travel to", "navigate to", "reach", "wanna go", "want to go", "goto",
    ]

    private static func englishTrip(_ words: [String]) -> ChatIntent? {
        let padded = " " + words.joined(separator: " ") + " "
        var origin: String?
        var target: [String] = []
        if let from = words.firstIndex(of: "from") {
            let after = words[(from + 1)...]
            if let to = after.firstIndex(of: "to") {
                origin = place(Array(after[..<to]))
                target = Array(after[(to + 1)...])
            } else if let to = words[..<from].lastIndex(of: "to") {
                // "go to X from Y"
                target = Array(words[(to + 1) ..< from])
                origin = place(Array(after))
            }
        } else if let range = triggers.lazy.compactMap({ padded.range(of: " \($0) ") }).first {
            target = padded[range.upperBound...].split(separator: " ").map(String.init)
        } else if words.first == "to" {
            target = Array(words.dropFirst())
        }
        if target.first == "to" { target.removeFirst() }
        if let cut = target.firstIndex(of: "by") { target = Array(target[..<cut]) }
        while let last = target.last, ["please", "now", "today", "tonight", "pls", "plz"].contains(last) {
            target.removeLast()
        }
        let name = target.joined(separator: " ")
        let notPlaces: Set = ["", "there", "it", "that", "walk", "take", "get", "pay", "go"]
        return notPlaces.contains(name) || here.contains(name) ? nil : .trip(from: origin, to: name)
    }

    /// nil means the current location.
    private static func place(_ words: [String]) -> String? {
        let name = words.joined(separator: " ")
        return name.isEmpty || here.contains(name) ? nil : name
    }
}
