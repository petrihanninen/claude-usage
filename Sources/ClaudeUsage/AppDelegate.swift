import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusController = StatusController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusController.start()
    }
}
