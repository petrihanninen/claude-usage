import AppKit
import ServiceManagement

// Register/unregister the app as a login item from the command line, e.g.
// /Applications/ClaudeUsage.app/Contents/MacOS/ClaudeUsage --enable-login
if CommandLine.arguments.contains("--enable-login") || CommandLine.arguments.contains("--disable-login") {
    let enable = CommandLine.arguments.contains("--enable-login")
    do {
        if enable {
            try SMAppService.mainApp.register()
        } else if SMAppService.mainApp.status == .enabled {
            try SMAppService.mainApp.unregister()
        }
        print("Launch at login \(enable ? "enabled" : "disabled") (status: \(SMAppService.mainApp.status.rawValue))")
    } catch {
        print("Failed to \(enable ? "enable" : "disable") launch at login: \(error.localizedDescription)")
        exit(1)
    }
    exit(0)
}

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
