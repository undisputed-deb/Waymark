import CoreLocation
import Observation

struct ChatMessage: Identifiable {
    let id = UUID()
    var isUser: Bool
    var language: ChatLanguage
    var bubble: ChatBubble
    /// The trip the bubble's buttons belong to.
    var trip: Trip?
}

/// The conversation: reads each message, asks the planner, writes the answer.
@MainActor @Observable
final class ChatModel {
    private(set) var messages: [ChatMessage] = []
    private(set) var language = ChatLanguage.english
    private(set) var isBusy = false
    private(set) var options: TripOptions?
    /// Set when we asked where the user is starting from.
    private var waitingDestination: String?

    let service: RouteService
    private let search: (String, Place?) async -> Place?
    private let location: () async -> Place?

    init(
        service: RouteService,
        search: @escaping (String, Place?) async -> Place?,
        location: @escaping () async -> Place?
    ) {
        self.service = service
        self.search = search
        self.location = location
    }

    private var reply: ChatReply {
        ChatReply(language)
    }

    func send(_ raw: String) async {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        messages.append(ChatMessage(isUser: true, language: language, bubble: ChatBubble(text: text)))
        let parsed = ChatParser.parse(text, current: language)
        language = parsed.language
        let waiting = waitingDestination
        waitingDestination = nil

        switch parsed.intent {
        case let .trip(from, to):
            await plan(from: from, to: to)
        case .unknown:
            if let waiting {
                await plan(from: ChatParser.words(text).joined(separator: " "), to: waiting)
            } else {
                answer(reply.smallTalk(.unknown))
            }
        case .language:
            if let options {
                answer(reply.trip(options), trip: options.trip)
            } else {
                answer(reply.smallTalk(.language))
            }
        case .greeting, .thanks, .help:
            answer(reply.smallTalk(parsed.intent))
        default:
            await followUp(parsed.intent)
        }
    }

    private func plan(from: String?, to: String) async {
        let current = await location()
        var start = current
        if let from {
            guard let found = await search(from, current) else { return answer(reply.notFound(from)) }
            start = found
        }
        guard let start else {
            waitingDestination = to
            return answer(reply.needStart)
        }
        guard let target = await search(to, start) else { return answer(reply.notFound(to)) }

        let results = ResultsModel(service: service)
        await results.load(from: start, to: target)
        let trip = Trip(from: start, to: target)
        let found = TripOptions(
            trip: trip,
            routes: results.routes,
            walkSeconds: results.walkSeconds,
            problem: results.transitProblem
        )
        options = found
        answer(reply.trip(found), trip: trip)
    }

    private func followUp(_ intent: ChatIntent) async {
        guard let options else { return answer(reply.needTrip) }
        switch intent {
        case .nextDeparture:
            let run = await nextRun(options)
            answer(reply.next(run, after: options.best))
        case .alerts:
            guard let route = options.best else {
                return answer([reply.transit(options)], trip: options.trip)
            }
            let query = RouteStatusQuery(route: route)
            let status = query.lines.isEmpty ? nil : try? await service.status(query.lines)
            answer(reply.alerts(status, query: query))
        default:
            answer(reply.followUp(intent, options), trip: options.trip)
        }
    }

    private func nextRun(_ options: TripOptions) async -> NextDeparture? {
        guard let route = options.best, let ask = NextDeparture.question(for: route) else { return nil }
        let response = try? await service.transit(ask.leg.from.place, options.trip.to, ask.time)
        return response.flatMap { NextDeparture.find(after: ask.leg, in: $0.itineraries) }
    }

    private func answer(_ text: String) {
        answer([ChatBubble(text: text)], trip: nil)
    }

    private func answer(_ bubbles: [ChatBubble], trip: Trip?) {
        messages += bubbles.map { ChatMessage(isUser: false, language: language, bubble: $0, trip: trip) }
    }
}
