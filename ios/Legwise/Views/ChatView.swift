import CoreLocation
import SwiftUI

/// Where a "route details" button leads.
private struct ChatDetail: Hashable {
    var route: Route
    var trip: Trip
}

struct ChatView: View {
    @State private var model: ChatModel
    @State private var draft = ""
    @FocusState private var typing: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(service: RouteService) {
        let location = LocationModel()
        var search: (String, Place?) async -> Place? = PlaceSearch.find
        var current: () async -> Place? = { await location.current() }
        #if DEBUG
            if SampleData.isOn {
                search = { _, _ in SampleData.work }
                current = { SampleData.origin }
            }
        #endif
        _model = State(initialValue: ChatModel(service: service, search: search, location: current))
    }

    private var voice: ChatVoice {
        ChatVoice(language: model.language)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        bubble(ChatMessage(isUser: false, language: .english, bubble: ChatBubble(text: """
                        Ask me how to get somewhere. আমি বাংলাতেও উত্তর দিতে পারি।
                        """)))
                        ForEach(model.messages) { bubble($0).id($0.id) }
                        if model.isBusy {
                            ProgressView(voice.say("Looking…", "খুঁজছি…")).id("busy")
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                // Show a new answer from its question down, not from its end.
                .onChange(of: model.messages.count) {
                    guard let question = model.messages.last(where: \.isUser) else { return }
                    withAnimation(reduceMotion ? nil : .default) { scroll.scrollTo(question.id, anchor: .top) }
                    if let answer = model.messages.last, !answer.isUser {
                        AccessibilityNotification.Announcement(answer.bubble.text).post()
                    }
                }
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ChatDetail.self) {
                RouteDetailView(route: $0.route, trip: $0.trip, service: model.service)
            }
        }
    }

    private func bubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.isUser { Spacer(minLength: 48) }
            VStack(alignment: .leading, spacing: 8) {
                Text(spoken(message))
                    .foregroundStyle(message.isUser ? Theme.onMode : Theme.ink)
                    .textSelection(.enabled)
                    .accessibilityLabel((message.isUser ? "You: " : "Legwise: ") + message.bubble.text)
                    .accessibilityIdentifier(message.isUser ? "chat-user" : "chat-answer")
                buttons(message)
            }
            .padding(12)
            .background(message.isUser ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 16))
            if !message.isUser { Spacer(minLength: 24) }
        }
    }

    /// Tells VoiceOver to read Bengali with a Bengali voice.
    private func spoken(_ message: ChatMessage) -> AttributedString {
        var text = AttributedString(message.bubble.text)
        if message.language == .bengali, !message.isUser { text.languageIdentifier = "bn" }
        return text
    }

    @ViewBuilder private func buttons(_ message: ChatMessage) -> some View {
        let voice = ChatVoice(language: message.language)
        if let route = message.bubble.detail, let trip = message.trip {
            NavigationLink(value: ChatDetail(route: route, trip: trip)) {
                Label(voice.say("Route details", "রুটের বিস্তারিত"), systemImage: "map")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("chat-detail")
        }
        if let leg = message.bubble.rideLeg {
            ForEach(RideProvider.allCases) { provider in
                Button {
                    openURL.ride(provider, leg: leg)
                } label: {
                    Text(voice.say("Open \(provider.rawValue)", "\(provider.rawValue) খুলুন"))
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var suggestions: [String] {
        if model.options == nil {
            return model.language == .english
                ? ["Go to 270 Park Avenue", "বাংলা", "Help"]
                : ["270 Park Avenue যাবো", "সাহায্য", "English"]
        }
        return model.language == .english
            ? ["How much?", "Fastest", "Step by step", "Next departure", "Any alerts?", "CO2"]
            : ["ভাড়া কত?", "সবচেয়ে দ্রুত", "ধাপে ধাপে", "পরেরটা কখন?", "অ্যালার্ট আছে?", "English"]
    }

    private var inputBar: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(suggestions, id: \.self) { text in
                        Button(text) { send(text) }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            HStack(alignment: .bottom) {
                TextField(voice.say("Where to?", "কোথায় যাবেন?"), text: $draft, axis: .vertical)
                    .lineLimit(1 ... 4)
                    .focused($typing)
                    .submitLabel(.send)
                    .onChange(of: draft) {
                        // A multi-line field turns Return into a newline instead of submitting.
                        if draft.contains("\n") { send(draft.replacingOccurrences(of: "\n", with: " ")) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.surface, in: .rect(cornerRadius: 20))
                    .accessibilityIdentifier("chat-field")
                Button {
                    send(draft)
                } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.largeTitle)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || model.isBusy)
                .accessibilityLabel(voice.say("Send", "পাঠান"))
                .accessibilityIdentifier("chat-send")
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func send(_ text: String) {
        guard !model.isBusy else { return }
        draft = ""
        typing = false // the answer is long, give it the whole screen
        Task { await model.send(text) }
    }
}
