import Foundation
@testable import Legwise
import Testing

struct ChatParserTests {
    @Test(arguments: [
        (
            "I wanna go to from my current location to shephard hall ccny",
            ChatIntent.trip(from: nil, to: "shephard hall ccny")
        ),
        ("go to 270 Park Avenue", ChatIntent.trip(from: nil, to: "270 park avenue")),
        ("how do I get to JFK please?", ChatIntent.trip(from: nil, to: "jfk")),
        ("from Penn Station to Times Square", ChatIntent.trip(from: "penn station", to: "times square")),
        ("i want to go to JFK from Penn Station", ChatIntent.trip(from: "penn station", to: "jfk")),
        ("ami shepard hall ccny jabo", ChatIntent.trip(from: nil, to: "shepard hall ccny")),
        ("penn station theke jfk jete chai", ChatIntent.trip(from: "penn station", to: "jfk")),
        ("শেপার্ড হল যেতে চাই", ChatIntent.trip(from: nil, to: "শেপার্ড হল")),
        ("আমি এখান থেকে 270 Park Avenue যাবো।", ChatIntent.trip(from: nil, to: "270 park avenue")),
    ])
    func trips(text: String, intent: ChatIntent) {
        #expect(ChatParser.parse(text, current: .english).intent == intent)
    }

    @Test(arguments: [
        ("how much?", ChatIntent.cost), ("how much is an uber", .ride), ("how long", .duration),
        ("how long to walk there", .walking), ("cheapest way?", .cheapest), ("which is fastest", .fastest),
        ("step by step", .steps), ("how do i get there", .steps), ("next departure", .nextDeparture),
        ("any elevator alerts", .alerts), ("co2?", .co2), ("show transit", .transit), ("koto taka", .cost),
        ("koto somoy lagbe", .duration), ("যেতে কত সময় লাগবে", .duration), ("ভাড়া কত?", .cost),
        ("সবচেয়ে দ্রুত", .fastest), ("kivabe jabo", .steps), ("hello", .greeting), ("thanks", .thanks),
        ("help", .help), ("what is the meaning of life", .unknown), ("bangla bolo", .language),
    ])
    func followUps(text: String, intent: ChatIntent) {
        #expect(ChatParser.parse(text, current: .english).intent == intent)
    }

    @Test(arguments: [
        ("bangla bolo", ChatLanguage.english, ChatLanguage.bengali),
        ("can you speak bengali", .english, .bengali),
        ("koto taka", .english, .bengali),
        ("shepard hall", .bengali, .bengali),
        ("uber?", .bengali, .bengali),
        ("how much", .bengali, .bengali),
        ("how much is the ride", .bengali, .english),
        ("English please", .bengali, .english),
        ("ইংরেজিতে বলো", .bengali, .english),
        ("go to jfk", .english, .english),
    ])
    func language(text: String, current: ChatLanguage, expected: ChatLanguage) {
        #expect(ChatParser.parse(text, current: current).language == expected)
    }

    @Test func searchRetriesWithoutTrailingWords() {
        #expect(PlaceSearch.candidates("shephard hall ccny") == ["shephard hall ccny", "shephard hall", "shephard"])
        #expect(PlaceSearch.candidates("শেপার্ড হল").contains("shepard hall"))
        #expect(PlaceSearch.candidates("২৭০ পার্ক অ্যাভিনিউ").contains("270 park avenue"))
    }
}

@MainActor struct ChatModelTests {
    private func model(service: RouteService = SampleData.service, location: Place? = SampleData.origin) -> ChatModel {
        ChatModel(service: service, search: { _, _ in SampleData.work }, location: { location })
    }

    private func answers(_ chat: ChatModel) -> [String] {
        chat.messages.filter { !$0.isUser }.map(\.bubble.text)
    }

    @Test func tripIsAnsweredWalkThenTransitThenRide() async {
        let chat = model()
        await chat.send("go to the office")
        let texts = answers(chat)
        #expect(texts.count == 3)
        #expect(texts[0].contains("Sample Office"))
        #expect(texts[0].contains("Walking would take"))
        #expect(texts[1].hasPrefix("Public transit"))
        #expect(texts[1].contains("board at"))
        #expect(texts[1].contains("Another option"))
        #expect(texts[2].contains("not an Uber or Lyft quote"))
        #expect(chat.messages.last?.bubble.rideLeg != nil)
        #expect(chat.messages.dropLast().last?.bubble.detail != nil)
    }

    @Test func shortWalkIsOfferedFirst() async {
        var near = SampleData.origin
        near.lat += 0.001
        let chat = ChatModel(service: SampleData.service, search: { _, _ in near }, location: { SampleData.origin })
        await chat.send("go to the corner")
        #expect(answers(chat).first?.contains("Walk: ") == true)
    }

    @Test func bengaliStaysBengaliAndKeepsNames() async {
        let chat = model()
        await chat.send("ami office jabo")
        await chat.send("uber?")
        #expect(chat.language == .bengali)
        #expect(answers(chat).last?.contains("রাইডশেয়ার") == true)
        #expect(answers(chat).first?.contains("Sample Office") == true)
        #expect(answers(chat)[1].contains("South Station"))
        await chat.send("step by step please, in english")
        #expect(chat.language == .english)
    }

    @Test(arguments: [
        "how much?", "how long?", "cheapest", "fastest", "walking", "next departure", "any alerts?", "co2",
    ])
    func followUpsUseTheLastTrip(question: String) async {
        let chat = model()
        await chat.send("go to the office")
        let before = chat.messages.count
        await chat.send(question)
        #expect(chat.messages.count == before + 2)
        #expect(chat.messages.last?.bubble.text.isEmpty == false)
    }

    @Test func followUpWithoutATripAsksForOne() async {
        let chat = model()
        await chat.send("how much?")
        #expect(answers(chat) == [ChatReply(.english).needTrip])
    }

    @Test func noLocationAsksForAStartThenPlans() async {
        let chat = model(location: nil)
        await chat.send("go to the office")
        #expect(answers(chat) == [ChatReply(.english).needStart])
        await chat.send("Davis")
        #expect(answers(chat).count == 4)
    }

    @Test func missingTransitIsSaidPlainly() async {
        var service = SampleData.service
        service.transit = { _, _, _ in throw PlanError.busy }
        let chat = model(service: service)
        await chat.send("office jabo")
        #expect(answers(chat)[1].contains("কোনো ট্রানজিট রুট পাইনি"))
        #expect(answers(chat)[1].contains("ব্যস্ত"))
    }

    /// The planner answers very short trips with a bike leg; that is not public transit.
    @Test func bikeOnlyItineraryIsNotTransit() async {
        var service = SampleData.service
        service.transit = { from, to, _ in
            let bike = SampleData.leg(.bike, from: from, to: to)
            let trip = Itinerary(
                startTime: bike.startTime, endTime: bike.endTime, durationSeconds: 0, transfers: 0, legs: [bike]
            )
            return PlanResponse(itineraries: [trip])
        }
        let chat = model(service: service)
        await chat.send("go to the office")
        #expect(answers(chat)[1].contains("no transit route"))
    }

    @Test func bengaliDigitsAndTimes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let voice = ChatVoice(language: .bengali, calendar: calendar)
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9, minute: 5)))
        #expect(voice.time(date) == "সকাল ৯:০৫")
        #expect(voice.minutes(65 * 60) == "১ ঘণ্টা ৫ মিনিট")
        #expect(voice.price(PriceEstimate(low: 3, high: 3, missingFare: false)) == "$৩.০০")
    }
}
