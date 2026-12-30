import Foundation

enum PlanError: Error, Equatable {
    case offline, notConfigured, rateLimited, busy, badResponse, server(String)

    var message: String {
        switch self {
        case .offline: "You're offline."
        case .notConfigured: "Transit isn't set up on the backend yet."
        case .rateLimited: "Too many searches. Wait a minute and try again."
        case .busy: "The transit service is busy. Try again soon."
        case .badResponse: "The transit service sent something we couldn't read."
        case let .server(text): text
        }
    }
}

private struct Failure: Decodable {
    var error: FailureBody
}

private struct FailureBody: Decodable {
    var code: String
}

struct BackendClient {
    var baseURL: URL
    var session: URLSession = .shared

    static var configured: BackendClient? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "LegwiseBackendURL") as? String,
              let url = URL(string: text), accepts(url, allowingHTTP: isDebug)
        else { return nil }
        return BackendClient(baseURL: url)
    }

    /// Release builds send trip endpoints over https only.
    static func accepts(_ url: URL, allowingHTTP: Bool) -> Bool {
        url.host() != nil && (url.scheme == "https" || (allowingHTTP && url.scheme == "http"))
    }

    private static var isDebug: Bool {
        #if DEBUG
            true
        #else
            false
        #endif
    }

    func planURL(from: Place, to: Place, at time: Date? = nil) -> URL? {
        var components = URLComponents(url: baseURL.appending(path: "plan"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "from", value: Self.coordinate(from)),
            URLQueryItem(name: "to", value: Self.coordinate(to)),
        ]
        // ISO8601Format writes UTC with "Z", so there is no "+" to escape.
        if let time { components?.queryItems?.append(URLQueryItem(name: "time", value: time.ISO8601Format())) }
        return components?.url
    }

    func statusURL(lines: [String]) -> URL? {
        var components = URLComponents(url: baseURL.appending(path: "status"), resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "lines", value: lines.joined(separator: ","))]
        return components?.url
    }

    /// 4 decimals is about 11 m: enough to plan with, no more precise than needed.
    private static func coordinate(_ place: Place) -> String {
        String(format: "%.4f,%.4f", place.lat, place.lon)
    }

    func plan(from: Place, to: Place, at time: Date? = nil) async throws -> PlanResponse {
        guard let url = planURL(from: from, to: to, at: time) else { throw PlanError.badResponse }
        let (data, status) = try await get(url)
        return try Self.decode(data, status: status)
    }

    func status(lines: [String]) async throws -> ServiceStatus {
        guard let url = statusURL(lines: lines) else { throw PlanError.badResponse }
        let (data, code) = try await get(url)
        guard code == 200 else { throw PlanError.server("Status check failed (\(code)).") }
        return try JSONDecoder().decode(ServiceStatus.self, from: data)
    }

    private func get(_ url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw PlanError.offline
        } catch is URLError {
            throw PlanError.server("Couldn't reach the transit service.")
        }
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func decode(_ data: Data, status: Int) throws -> PlanResponse {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard status == 200 else {
            switch (try? decoder.decode(Failure.self, from: data))?.error.code {
            case "not_configured": throw PlanError.notConfigured
            case "rate_limited": throw PlanError.rateLimited
            case "upstream_busy": throw PlanError.busy
            default: throw PlanError.server("The transit service had a problem (\(status)).")
            }
        }
        do {
            return try decoder.decode(PlanResponse.self, from: data)
        } catch {
            throw PlanError.badResponse
        }
    }
}
