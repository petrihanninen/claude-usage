import AppKit

// Headless check mode: `ClaudeUsage --check` fetches usage once and prints it,
// so the credential + network path can be verified from a terminal.
if CommandLine.arguments.contains("--check") {
    switch UsageClient.shared.fetchSync() {
    case .success(let snapshot):
        for limit in snapshot.limits {
            let reset = limit.resetsAt.map { " (resets \($0))" } ?? ""
            print("\(limit.label): \(Int(limit.percent.rounded()))% [\(limit.severity)]\(reset)")
        }
    case .failure(let error):
        print("Error: \(error.message)")
        exit(1)
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
