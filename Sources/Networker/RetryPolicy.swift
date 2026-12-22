import Foundation

/// Opt-in retries for GET requests with transient transport errors or HTTP statuses.
public struct RetryPolicy: Sendable {
    /// Performs one attempt, including the initial request.
    public static let none = RetryPolicy(maxAttempts: 1)

    let maxAttempts: Int
    private let initialDelay: TimeInterval
    private let maximumDelay: TimeInterval

    /// Configures exponential backoff in seconds. The attempt count includes the first request.
    ///
    /// Invalid limits disable retries. A server delay above the limit stops retries.
    public init(maxAttempts: Int, initialDelay: TimeInterval = 0.5, maximumDelay: TimeInterval = 30) {
        self.maxAttempts = maxAttempts
        self.initialDelay = initialDelay
        self.maximumDelay = maximumDelay
    }

    package func delay(
        after attempt: Int,
        response: HTTPURLResponse? = nil,
        error: URLError? = nil,
        now: Date? = nil
    ) -> TimeInterval? {
        guard attempt < maxAttempts, initialDelay >= 0, initialDelay.isFinite,
            maximumDelay.isFinite, maximumDelay >= initialDelay
        else { return nil }

        var seconds = min(initialDelay * pow(2, Double(attempt - 1)), maximumDelay)
        if let response {
            guard [408, 429, 500, 502, 503, 504].contains(response.statusCode) else { return nil }
            if let value = response.value(forHTTPHeaderField: "Retry-After") {
                guard let minimum = Self.serverDelay(value, now: now ?? Date()), minimum <= maximumDelay
                else {
                    return nil
                }
                seconds = max(seconds, minimum)
            }
        } else {
            guard let error, [.timedOut, .networkConnectionLost, .cannotConnectToHost].contains(error.code)
            else { return nil }
        }
        return seconds.isFinite && seconds < Double(UInt64.max) / 1_000_000_000 ? seconds : nil
    }

    private static func serverDelay(_ value: String, now: Date) -> TimeInterval? {
        let text = value.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty, text.utf8.allSatisfy({ (48...57).contains($0) }) {
            return TimeInterval(text)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.date(from: text)?.timeIntervalSince(now)
    }
}
