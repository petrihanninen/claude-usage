import Foundation

final class UsageClient {
    static let shared = UsageClient()

    private static let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private static let keychainService = "Claude Code-credentials"

    func fetch(completion: @escaping (Result<UsageSnapshot, UsageError>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let result = self.fetchSync()
            DispatchQueue.main.async { completion(result) }
        }
    }

    func fetchSync() -> Result<UsageSnapshot, UsageError> {
        let token: String
        switch Self.accessToken() {
        case .success(let value): token = value
        case .failure(let error): return .failure(error)
        }

        var request = URLRequest(url: Self.usageURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15

        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<UsageSnapshot, UsageError> = .failure(.network("no response"))

        URLSession.shared.dataTask(with: request) { data, response, error in
            defer { semaphore.signal() }
            if let error {
                result = .failure(.network(error.localizedDescription))
                return
            }
            guard let http = response as? HTTPURLResponse, let data else {
                result = .failure(.network("no response"))
                return
            }
            guard http.statusCode == 200 else {
                switch http.statusCode {
                case 401:
                    result = .failure(.tokenExpired)
                case 429:
                    result = .failure(.rateLimited(retryAt: Self.retryDate(from: http)))
                default:
                    result = .failure(.http(http.statusCode))
                }
                return
            }
            do {
                result = .success(try UsageParser.parse(data))
            } catch let usageError as UsageError {
                result = .failure(usageError)
            } catch {
                result = .failure(.badResponse(error.localizedDescription))
            }
        }.resume()

        semaphore.wait()
        return result
    }

    // Retry-After is either delta-seconds or an HTTP-date (RFC 9110).
    private static func retryDate(from response: HTTPURLResponse) -> Date? {
        guard let header = response.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespaces) else { return nil }
        if let seconds = TimeInterval(header), seconds >= 0 {
            return Date().addingTimeInterval(seconds)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: header)
    }

    // Claude Code writes its OAuth credentials with the `security` CLI, so that
    // binary is on the keychain item's ACL. Reading through it avoids the
    // per-app keychain prompt an ad-hoc-signed app would otherwise trigger on
    // every rebuild.
    private static func accessToken() -> Result<String, UsageError> {
        var json: Data?

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", keychainService, "-w"]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = Pipe()
        if (try? process.run()) != nil {
            let data = stdout.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if process.terminationStatus == 0, !data.isEmpty {
                json = data
            }
        }

        if json == nil {
            let fileURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".claude/.credentials.json")
            json = try? Data(contentsOf: fileURL)
        }

        guard let json,
              let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = (oauth["accessToken"] as? String)?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty else {
            return .failure(.notLoggedIn)
        }
        return .success(token)
    }
}
