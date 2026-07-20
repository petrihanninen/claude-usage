import AppKit

enum SeverityColor {
    static func color(percent: Double, severity: String) -> NSColor {
        switch severity {
        case "exceeded", "critical", "at_limit", "error": return .systemRed
        case "warning", "elevated", "high": return .systemOrange
        default: break
        }
        if percent >= 90 { return .systemRed }
        if percent >= 70 { return .systemOrange }
        return .systemGreen
    }
}

enum SparkIcon {
    // Claude's spark mark, approximated as an uneven starburst. Drawn as a
    // template image so it follows the menu bar's light/dark appearance.
    static let image: NSImage = {
        let size = NSSize(width: 17, height: 17)
        let image = NSImage(size: size, flipped: false) { _ in
            let center = NSPoint(x: 8.5, y: 8.5)
            let lengths: [CGFloat] = [7.8, 5.8, 7.2, 6.0, 7.8, 5.8, 7.2, 6.0]
            let path = NSBezierPath()
            for (index, length) in lengths.enumerated() {
                let angle = CGFloat(index) / CGFloat(lengths.count) * 2 * .pi + .pi / 2
                let tip = NSPoint(x: center.x + cos(angle) * length,
                                  y: center.y + sin(angle) * length)
                let across = angle + .pi / 2
                let halfWidth: CGFloat = 1.15
                let base1 = NSPoint(x: center.x + cos(across) * halfWidth,
                                    y: center.y + sin(across) * halfWidth)
                let base2 = NSPoint(x: center.x - cos(across) * halfWidth,
                                    y: center.y - sin(across) * halfWidth)
                path.move(to: base1)
                path.line(to: tip)
                path.line(to: base2)
                path.close()
            }
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

final class BarView: NSView {
    private let fraction: CGFloat
    private let color: NSColor

    init(frame: NSRect, fraction: CGFloat, color: NSColor) {
        self.fraction = max(0, min(1, fraction))
        self.color = color
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        let track = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        NSColor.quaternaryLabelColor.setFill()
        track.fill()

        guard fraction > 0 else { return }
        let width = max(bounds.height, bounds.width * fraction)
        let fillRect = NSRect(x: 0, y: 0, width: width, height: bounds.height)
        let fill = NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius)
        color.setFill()
        fill.fill()
    }
}

final class LimitRowView: NSView {
    static let width: CGFloat = 280
    static let height: CGFloat = 56

    init(limit: UsageLimit) {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: Self.height))

        let inset: CGFloat = 16
        let contentWidth = Self.width - inset * 2
        let color = SeverityColor.color(percent: limit.percent, severity: limit.severity)

        let name = NSTextField(labelWithString: limit.label)
        name.font = .systemFont(ofSize: 13, weight: .medium)
        name.frame = NSRect(x: inset, y: 34, width: contentWidth - 60, height: 17)

        let percent = NSTextField(labelWithString: "\(Int(limit.percent.rounded()))%")
        percent.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        percent.alignment = .right
        percent.frame = NSRect(x: Self.width - inset - 56, y: 34, width: 56, height: 17)

        let bar = BarView(frame: NSRect(x: inset, y: 25, width: contentWidth, height: 5),
                          fraction: limit.percent / 100, color: color)

        let detail = NSTextField(labelWithString: Self.resetText(limit.resetsAt))
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = .secondaryLabelColor
        detail.frame = NSRect(x: inset, y: 6, width: contentWidth, height: 15)

        addSubview(name)
        addSubview(percent)
        addSubview(bar)
        addSubview(detail)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    static func resetText(_ date: Date?) -> String {
        guard let date else { return "" }
        let seconds = date.timeIntervalSinceNow
        if seconds <= 60 { return "Resets in under a minute" }
        if seconds < 24 * 3600 {
            let hours = Int(seconds) / 3600
            let minutes = (Int(seconds) % 3600) / 60
            return hours > 0 ? "Resets in \(hours) h \(minutes) min" : "Resets in \(minutes) min"
        }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE jj:mm")
        return "Resets \(formatter.string(from: date))"
    }
}
