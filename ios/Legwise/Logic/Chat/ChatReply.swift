import Foundation

/// One bubble from the assistant, with the buttons that go under it.
struct ChatBubble: Equatable {
    var text: String
    var detail: Route?
    var rideLeg: Leg?
}

/// Writes answers from planner data only.
struct ChatReply {
    var voice: ChatVoice

    init(_ language: ChatLanguage, calendar: Calendar = .current) {
        voice = ChatVoice(language: language, calendar: calendar)
    }

    private func say(_ english: String, _ bengali: String) -> String {
        voice.say(english, bengali)
    }

    // MARK: Whole trip

    /// Walk (or why not), then transit, then rideshare last.
    func trip(_ options: TripOptions) -> [ChatBubble] {
        let from = voice.name(options.trip.from.name)
        let address = options.trip.to.subtitle.isEmpty ? "" : " (\(options.trip.to.subtitle))"
        let to = options.trip.to.name + address
        let picked = say("From \(from) to \(to).", "\(from) থেকে \(to)। এই জায়গাটাই ধরেছি।")
        var bubbles = [ChatBubble(text: picked + "\n\n" + walking(options), detail: nil)]
        bubbles[0].detail = options.isWalkable ? options.walk : nil
        bubbles.append(transit(options))
        bubbles.append(ride(options))
        return bubbles
    }

    func walking(_ options: TripOptions) -> String {
        guard let seconds = options.walkSeconds else {
            return say("I couldn't get a walking time.", "হেঁটে যেতে কত সময় লাগবে সেটা বের করতে পারিনি।")
        }
        let time = voice.minutes(seconds)
        let far = options.walk?.legs.first.map { ", " + voice.distance($0.distanceMeters) } ?? ""
        if options.isWalkable {
            return say("Walk: \(time)\(far). Free, no CO2.", "হেঁটে: \(time)\(far)। ফ্রি, কোনো CO2 নেই।")
        }
        return say("Walking would take \(time), so I wouldn't.", "হেঁটে গেলে \(time) লাগবে, তাই না হাঁটাই ভালো।")
    }

    func transit(_ options: TripOptions) -> ChatBubble {
        guard let best = options.best else {
            let why = options.problem.map { " " + voice.problem($0) } ?? ""
            return ChatBubble(text: say(
                "Public transit: I have no transit route for this trip right now.",
                "পাবলিক ট্রান্সপোর্ট: এই ট্রিপের জন্য এখন কোনো ট্রানজিট রুট পাইনি।"
            ) + why)
        }
        var lines = [
            say("Public transit (best)", "পাবলিক ট্রান্সপোর্ট (সেরা)"),
            summary(best),
            steps(best),
        ]
        if let other = options.alternative {
            let names = other.legs.filter(\.mode.isTransit).map(voice.line).joined(separator: " → ")
            lines.append(say("Another option: ", "আরেকটা উপায়: ") + names + ". " + summary(other))
        }
        return ChatBubble(text: lines.joined(separator: "\n\n"), detail: best)
    }

    private func summary(_ route: Route) -> String {
        let time = voice.minutes(route.duration)
        let arrive = voice.time(route.arrival)
        let fare = voice.price(route.price)
        let co2 = voice.co2(route.co2)
        return say(
            "\(time), arrive \(arrive). Fare: \(fare). \(co2).",
            "মোট \(time), পৌঁছাবেন \(arrive)-এ। ভাড়া: \(fare)। \(co2)।"
        )
    }

    func steps(_ route: Route) -> String {
        route.legs.enumerated().map { index, leg in
            voice.digits("\(index + 1). ") + step(leg)
        }.joined(separator: "\n")
    }

    private func step(_ leg: Leg) -> String {
        let to = voice.name(leg.to.name)
        let time = voice.minutes(leg.duration)
        if leg.mode == .walk { return say("Walk to \(to) (\(time)).", "হেঁটে \(to)-এ যান (\(time))।") }
        if leg.mode == .car { return say("Ride to \(to) (\(time)).", "গাড়িতে \(to)-এ যান (\(time))।") }
        // Bikes and scooters aren't boarded.
        if !leg.mode.isTransit { return say(
            "\(leg.title) to \(to) (\(time)).",
            "\(voice.line(leg)) করে \(to)-এ যান (\(time))।"
        ) }
        let from = voice.name(leg.from.name)
        let line = voice.line(leg)
        let toward = leg.headsign.map { say(" toward \($0)", " (\($0)-এর দিকে)") } ?? ""
        let count = leg.stops.isEmpty ? "" : say(
            " after \(leg.stops.count + 1) stops",
            " \(voice.digits("\(leg.stops.count + 1)"))টা স্টপ পরে"
        )
        let leaves = voice.time(leg.startTime)
        let arrives = voice.time(leg.endTime)
        let live = leg.realtime ? say("Live", "লাইভ সময়") : say("Scheduled", "শিডিউল অনুযায়ী")
        return say(
            "\(line)\(toward): board at \(from) at \(leaves), get off at \(to)\(count) at \(arrives). \(live).",
            "\(line)\(toward): \(from) থেকে \(leaves)-এ উঠুন,\(count) \(to)-এ নামুন \(arrives)-এ। \(live)।"
        )
    }

    func ride(_ options: TripOptions) -> ChatBubble {
        guard let ride = options.ride, let leg = ride.legs.first else {
            return ChatBubble(text: say(
                "Rideshare: I couldn't get a driving route, so no estimate.",
                "রাইডশেয়ার: গাড়ির রাস্তা পাইনি, তাই কোনো হিসাব দিতে পারছি না।"
            ))
        }
        let time = voice.minutes(ride.duration)
        let price = voice.price(ride.price)
        let co2 = voice.co2(ride.co2)
        return ChatBubble(
            text: say(
                "Rideshare: about \(time) in the car plus pickup. \(price). \(co2).\n"
                    + "This is our estimate, not an Uber or Lyft quote.",
                "রাইডশেয়ার: গাড়িতে প্রায় \(time), সাথে গাড়ি আসার অপেক্ষা। \(price)। \(co2)।\n"
                    + "এটা আমাদের আনুমানিক হিসাব, Uber বা Lyft-এর দেওয়া দাম না।"
            ),
            rideLeg: leg
        )
    }

    // MARK: Follow-ups

    /// Departure and alerts need a network call, so ChatModel writes those with `next` and `alerts`.
    func followUp(_ intent: ChatIntent, _ options: TripOptions) -> [ChatBubble] {
        switch intent {
        case .walking: [ChatBubble(text: walking(options), detail: options.walk)]
        case .transit, .steps: [transit(options)]
        case .ride: [ride(options)]
        case .cost: [ChatBubble(text: compare(options, voice.price) { $0.price })]
        case .duration: [ChatBubble(text: compare(options, voice.minutes) { $0.duration })]
        case .co2: [ChatBubble(text: compare(options, voice.co2) { $0.co2 })]
        case .cheapest: [ChatBubble(text: cheapest(options))]
        case .fastest: [ChatBubble(text: fastest(options))]
        default: trip(options)
        }
    }

    private func ways(_ options: TripOptions) -> [(name: String, route: Route)] {
        [
            (say("Walking", "হেঁটে"), options.walk),
            (say("Transit", "ট্রানজিট"), options.best),
            (say("Rideshare (our estimate)", "রাইডশেয়ার (আমাদের আনুমানিক)"), options.ride),
        ].compactMap { name, route in route.map { (name, $0) } }
    }

    private func compare<Value>(
        _ options: TripOptions, _ text: (Value) -> String, _ value: (Route) -> Value
    ) -> String {
        let lines = ways(options).map { "\($0.name): \(text(value($0.route)))" }
        return lines.isEmpty ? nothing : lines.joined(separator: "\n")
    }

    private var nothing: String {
        say("I don't have any route for this trip.", "এই ট্রিপের কোনো রুট আমার কাছে নেই।")
    }

    private func cheapest(_ options: TripOptions) -> String {
        var lines: [String] = []
        if options.isWalkable {
            lines.append(say("Walking is cheapest: free.", "সবচেয়ে সস্তা হেঁটে যাওয়া: ফ্রি।"))
        }
        let paid = ways(options).filter { $0.route.legs.contains { $0.mode != .walk } }
        // An unknown fare could be anything, so it can't win.
        let priced = paid.filter { !$0.route.price.missingFare }
        if let best = priced.min(by: { $0.route.price.midpoint < $1.route.price.midpoint }) {
            let price = voice.price(best.route.price)
            lines.append(say(
                "Cheapest paid option: \(best.name), \(price).",
                "টাকা লাগে এমন উপায়ের মধ্যে সবচেয়ে সস্তা: \(best.name), \(price)।"
            ))
        } else if !paid.isEmpty {
            lines.append(say("I don't know the fares, so I can't compare.", "ভাড়া জানা নেই, তাই তুলনা করতে পারছি না।"))
        }
        return lines.isEmpty ? nothing : lines.joined(separator: "\n")
    }

    private func fastest(_ options: TripOptions) -> String {
        guard let best = ways(options).min(by: { $0.route.duration < $1.route.duration }) else { return nothing }
        let time = voice.minutes(best.route.duration)
        return say("Fastest: \(best.name), \(time).", "সবচেয়ে তাড়াতাড়ি: \(best.name), \(time)।")
            + "\n\n" + compare(options, voice.minutes) { $0.duration }
    }

    func next(_ run: NextDeparture?, after route: Route?) -> String {
        guard let leg = route?.legs.first(where: \.mode.isTransit) else {
            return say("There's no transit line in this trip to check.", "এই ট্রিপে দেখার মতো কোনো ট্রানজিট লাইন নেই।")
        }
        let line = voice.line(leg)
        let stop = voice.name(leg.from.name)
        let first = say(
            "\(line) leaves \(stop) at \(voice.time(leg.startTime)).",
            "\(line) \(stop) থেকে ছাড়বে \(voice.time(leg.startTime))-এ।"
        )
        guard let run else {
            return first + " " + say("I couldn't get the one after that.", "তার পরেরটার সময় পাইনি।")
        }
        let live = run.realtime ? say("live", "লাইভ") : say("scheduled", "শিডিউল অনুযায়ী")
        return first + " " + say(
            "Next one: \(voice.time(run.departure)) (\(live)), arriving \(voice.time(run.arrival)).",
            "পরেরটা \(voice.time(run.departure))-এ (\(live)), পৌঁছাবে \(voice.time(run.arrival))-এ।"
        )
    }

    /// nil status means the feed couldn't be reached.
    func alerts(_ status: ServiceStatus?, query: RouteStatusQuery) -> String {
        if query.lines.isEmpty {
            return say("I only have alerts for MTA subway and bus lines.", "শুধু MTA সাবওয়ে আর বাসের অ্যালার্ট আমার কাছে আছে।")
        }
        guard let status else {
            return say("I couldn't check alerts right now.", "এখন অ্যালার্ট দেখতে পারছি না।")
        }
        var lines = status.alerts.map { "\($0.line): \($0.text)" }
        lines += query.outages(in: status.elevators).map {
            say("Elevator out at ", "লিফট বন্ধ: ") + "\($0.station) (\($0.serving))"
        }
        let used = query.lines.joined(separator: ", ")
        if lines.isEmpty {
            return say(
                "No current alerts or elevator outages listed for \(used).",
                "\(used)-এর জন্য এখন কোনো অ্যালার্ট বা বন্ধ লিফট দেখাচ্ছে না।"
            )
        }
        return say("Alerts for \(used):\n", "\(used)-এর অ্যালার্ট:\n") + lines.joined(separator: "\n")
    }

    // MARK: Small talk and problems

    var help: String {
        say(
            "Tell me where you want to go, like \"go to 270 Park Avenue\" or \"from Penn Station to JFK\". "
                + "Then ask about price, time, cheapest, fastest, steps, walking, Uber, next departure, alerts or CO2.",
            "কোথায় যেতে চান বলুন, যেমন \"270 Park Avenue যাবো\" বা \"Penn Station থেকে JFK যাবো\"। "
                + "তারপর ভাড়া, সময়, সবচেয়ে সস্তা, দ্রুত, ধাপে ধাপে রাস্তা, হাঁটা, Uber, পরের ট্রেন, অ্যালার্ট বা CO2 জিজ্ঞেস করতে পারেন।"
        )
    }

    func smallTalk(_ intent: ChatIntent) -> String {
        switch intent {
        case .greeting: say("Hi! Where do you want to go?", "হ্যালো! কোথায় যেতে চান?")
        case .thanks: say("You're welcome. Safe trip!", "আপনাকে স্বাগতম। ভালোভাবে যান!")
        case .help: help
        case .language: say("Sure, English from now on. ", "ঠিক আছে, এখন থেকে বাংলায় বলবো। ") + help
        default: say("I didn't get that. I only answer trip questions. ", "বুঝতে পারিনি। আমি শুধু যাতায়াতের প্রশ্নের উত্তর দিই। ") + help
        }
    }

    var needTrip: String {
        say("Tell me where you're going first.", "আগে বলুন কোথায় যাবেন।")
    }

    var needStart: String {
        say(
            "I can't get your location. Where are you starting from?",
            "আপনার লোকেশন পাচ্ছি না। কোথা থেকে রওনা দেবেন?"
        )
    }

    func notFound(_ query: String) -> String {
        say(
            "I couldn't find \"\(query)\". Try the full name or street address.",
            "\"\(query)\" খুঁজে পাইনি। নামটা ইংরেজিতে বা পুরো ঠিকানা লিখে দেখুন।"
        )
    }
}
