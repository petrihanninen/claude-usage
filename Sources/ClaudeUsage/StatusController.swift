import AppKit
import ServiceManagement

final class StatusController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var timer: Timer?
    private var snapshot: UsageSnapshot?
    private var lastError: UsageError?
    private var inFlight = false
    // After a 429, hold off automatic fetches until this date.
    private var backoffUntil = Date.distantPast

    func start() {
        if let button = statusItem.button {
            button.image = SparkIcon.image
            button.imagePosition = .imageLeft
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.title = " …"
        }
        menu.delegate = self
        statusItem.menu = menu
        rebuildMenu()
        refresh()

        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.autoRefresh()
        }
        timer?.tolerance = 10

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.autoRefresh()
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        // Don't refetch on every open — the data is at most a minute old anyway.
        if let snapshot, Date().timeIntervalSince(snapshot.fetchedAt) < 30, lastError == nil {
            return
        }
        autoRefresh()
    }

    private func autoRefresh() {
        guard Date() >= backoffUntil else { return }
        refresh()
    }

    @objc func refresh() {
        guard !inFlight else { return }
        inFlight = true
        UsageClient.shared.fetch { [weak self] result in
            guard let self else { return }
            self.inFlight = false
            switch result {
            case .success(let snapshot):
                self.snapshot = snapshot
                self.lastError = nil
                self.backoffUntil = .distantPast
            case .failure(let error):
                self.lastError = error
                if case .rateLimited(let retryAt) = error {
                    self.backoffUntil = retryAt ?? Date().addingTimeInterval(300)
                }
            }
            self.updateButton()
            self.rebuildMenu()
        }
    }

    private func updateButton() {
        guard let button = statusItem.button else { return }
        if let session = snapshot?.session {
            let stale = lastError != nil ? "⚠︎" : ""
            button.title = String(format: " %.0f%%%@", session.percent, stale)
            button.toolTip = snapshot?.limits
                .map { "\($0.label): \(Int($0.percent.rounded()))%" }
                .joined(separator: "\n")
        } else {
            button.title = lastError == nil ? " …" : " –"
            button.toolTip = lastError?.message
        }
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        if let snapshot {
            for limit in snapshot.limits {
                let item = NSMenuItem()
                item.view = LimitRowView(limit: limit)
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        if let lastError {
            let item = NSMenuItem(title: "⚠️ \(lastError.message)", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            menu.addItem(.separator())
        }

        if let snapshot {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            let item = NSMenuItem(title: "Updated at \(formatter.string(from: snapshot.fetchedAt))",
                                  action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }

        let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(refresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let openItem = NSMenuItem(title: "Open Usage on claude.ai…", action: #selector(openUsagePage),
                                  keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin),
                                   keyEquivalent: "")
        loginItem.target = self
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Claude Usage", action: #selector(NSApplication.terminate(_:)),
                                  keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    @objc private func openUsagePage() {
        NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/usage")!)
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            NSLog("Launch at login toggle failed: \(error)")
        }
        rebuildMenu()
    }
}
