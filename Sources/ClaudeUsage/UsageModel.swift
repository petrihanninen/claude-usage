import Foundation

struct UsageLimit {
    let kind: String
    let label: String
    let percent: Double
    let severity: String
    let resetsAt: Date?
}

struct UsageSnapshot {
    let limits: [UsageLimit]
    let fetchedAt: Date

    var session: UsageLimit? {
        limits.first { $0.kind == "session" } ?? limits.first
    }
}

enum UsageError: Error {
    case notLoggedIn
    case tokenExpired
    case rateLimited(retryAt: Date?)
    case http(Int)
    case network(String)
    case badResponse(String)

    var message: String {
        switch self {
        case .notLoggedIn:
            return "No Claude Code credentials found — sign in with the claude CLI first."
        case .tokenExpired:
            return "Token expired — open Claude Code once to refresh it."
        case .rateLimited(let retryAt):
            if let retryAt {
                let formatter = DateFormatter()
                formatter.timeStyle = .short
                return "Rate limited — retrying after \(formatter.string(from: retryAt))."
            }
            return "Rate limited — will retry automatically."
        case .http(let code):
            return "Anthropic API returned HTTP \(code)."
        case .network(let detail):
            return "Network error: \(detail)"
        case .badResponse(let detail):
            return "Unexpected response: \(detail)"
        }
    }
}

enum UsageParser {
    static func parse(_ data: Data) throws -> UsageSnapshot {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw UsageError.badResponse("not a JSON object")
        }

        var limits: [UsageLimit] = []

        if let entries = root["limits"] as? [[String: Any]], !entries.isEmpty {
            for entry in entries {
                guard let kind = entry["kind"] as? String else { continue }
                let percent = (entry["percent"] as? NSNumber)?.doubleValue ?? 0
                let severity = entry["severity"] as? String ?? "normal"
                let resetsAt = (entry["resets_at"] as? String).flatMap(parseDate)

                let label: String
                switch kind {
                case "session":
                    label = "Current session"
                case "weekly_all":
                    label = "Weekly · all models"
                case "weekly_scoped":
                    var name = "model"
                    if let scope = entry["scope"] as? [String: Any],
                       let model = scope["model"] as? [String: Any],
                       let display = model["display_name"] as? String {
                        name = display
                    }
                    label = "Weekly · \(name)"
                default:
                    label = kind.replacingOccurrences(of: "_", with: " ").capitalized
                }
                limits.append(UsageLimit(kind: kind, label: label, percent: percent,
                                         severity: severity, resetsAt: resetsAt))
            }
        } else {
            // Older response shape: top-level five_hour / seven_day buckets.
            func bucket(_ key: String, kind: String, label: String) {
                guard let dict = root[key] as? [String: Any],
                      let utilization = dict["utilization"] as? NSNumber else { return }
                limits.append(UsageLimit(kind: kind, label: label,
                                         percent: utilization.doubleValue, severity: "normal",
                                         resetsAt: (dict["resets_at"] as? String).flatMap(parseDate)))
            }
            bucket("five_hour", kind: "session", label: "Current session")
            bucket("seven_day", kind: "weekly_all", label: "Weekly · all models")
        }

        guard !limits.isEmpty else {
            throw UsageError.badResponse("no usage limits in response")
        }
        return UsageSnapshot(limits: limits, fetchedAt: Date())
    }

    static func parseDate(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }
}
