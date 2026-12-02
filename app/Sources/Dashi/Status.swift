import AppKit

/// Agent state written by Claude Code hooks into
/// ~/Library/Caches/dashi/status/<DASHI_TAB> (see hooks/dashi-status.sh).
enum AgentState: String {
    case working, attention, done
}

@MainActor
final class StatusStore {
    static let shared = StatusStore()
    static let dir: URL = {
        let u = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/dashi/status", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private var timer: Timer?

    func start() {
        _ = Self.dir
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in
            MainActor.assumeIsolated { StatusStore.shared.tick() }
        }
    }

    func state(for tab: String) -> AgentState? {
        let url = Self.dir.appendingPathComponent(tab)
        guard let s = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return AgentState(rawValue: s.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func clear(_ tab: String) {
        try? FileManager.default.removeItem(at: Self.dir.appendingPathComponent(tab))
    }

    private func tick() {
        var waiting = 0
        for c in TabController.all {
            c.refresh()
            if c.agentState == .attention { waiting += 1 }
        }
        waiting += ChatStore.shared.waitingCount
        NSApp.dockTile.badgeLabel = waiting > 0 ? "\(waiting)" : nil
    }
}

/// Onigiri pixel (mascote do Bento) balançando enquanto o agente trabalha.
final class ClawdView: NSView {
    // o = contorno, w = arroz, n = alga, e = olho, k = bochecha
    private static let sprite: [String] = [
        ".....oo.....",
        "....owwo....",
        "...owwwwo...",
        "..owwwwwwo..",
        "..owewwewo..",
        ".owkwwwwkwo.",
        ".owwwwwwwwo.",
        "owwnnnnnnwwo",
        "ownnnnnnnnwo",
        "onnnnnnnnnno",
        ".oooooooooo.",
    ]
    private static let colors: [Character: NSColor] = [
        "o": hex(0x2b1d17), "w": hex(0xfffaf2), "n": hex(0x2f4a35), "e": hex(0x2b1d17), "k": hex(0xf1a5a0),
    ]
    private static let px: CGFloat = 1.4

    private var timer: Timer?
    private var t: Double = 0

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 24, height: 16) }

    func setAnimating(_ on: Bool) {
        timer?.invalidate(); timer = nil
        guard on else { return }
        let tm = Timer(timeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.t += 1.0 / 20
                self.needsDisplay = true
            }
        }
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
    }

    override func draw(_ dirtyRect: NSRect) {
        let px = Self.px
        let rows = Self.sprite.count, cols = Self.sprite[0].count
        // pulinho: sobe e desce, e inclina de um lado pro outro (passo de 1 pixel)
        let phase = t * 2 * .pi / 0.9
        let bob = (max(0, sin(phase)) * 2 * 2).rounded() / 2
        let lean = Int((sin(phase / 2) * 1.2).rounded())
        let originY = (bounds.height - CGFloat(rows) * px) / 2 - bob + 1
        let originX = (bounds.width - CGFloat(cols) * px) / 2
        let blink = t.truncatingRemainder(dividingBy: 2.8) > 2.65
        for (r, row) in Self.sprite.enumerated() {
            // topo inclina mais que a base
            let shift = CGFloat(r < 4 ? lean : 0) * px * 0.5
            for (c, ch) in row.enumerated() where ch != "." {
                var key = ch
                if blink && ch == "e" { key = "w" }
                guard let col = Self.colors[key] else { continue }
                col.setFill()
                NSRect(x: originX + CGFloat(c) * px + shift, y: originY + CGFloat(r) * px,
                       width: px, height: px).fill()
            }
            if blink && r == 4 {
                Self.colors["o"]!.setFill()
                for c in [4, 7] { NSRect(x: originX + CGFloat(c) * px + shift, y: originY + (CGFloat(r) + 0.6) * px, width: px, height: px * 0.4).fill() }
            }
        }
    }
}

/// Small native indicator: floating Clawd while working, SF Symbols otherwise.
final class StatusIndicator: NSView {
    private let spinner = ClawdView()
    private let image = NSImageView()
    private var widthC: NSLayoutConstraint!

    var state: AgentState? {
        didSet { if state != oldValue { apply() } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        for (v, w, h) in [(spinner, 24, 16), (image, 12, 12)] as [(NSView, CGFloat, CGFloat)] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
            NSLayoutConstraint.activate([
                v.centerXAnchor.constraint(equalTo: centerXAnchor),
                v.centerYAnchor.constraint(equalTo: centerYAnchor),
                v.widthAnchor.constraint(equalToConstant: w),
                v.heightAnchor.constraint(equalToConstant: h),
            ])
        }
        widthC = widthAnchor.constraint(equalToConstant: 16)
        NSLayoutConstraint.activate([widthC, heightAnchor.constraint(equalToConstant: 16)])
        apply()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func apply() {
        isHidden = state == nil
        widthC?.constant = state == .working ? 24 : 16
        spinner.isHidden = state != .working
        switch state {
        case .working:
            image.isHidden = true
            spinner.setAnimating(true)
            toolTip = "Bento trabalhando"
        case .attention:
            spinner.setAnimating(false)
            image.isHidden = false
            image.image = Self.symbol("exclamationmark.circle.fill", .systemOrange)
            toolTip = "Esperando você"
        case .done:
            spinner.setAnimating(false)
            image.isHidden = false
            image.image = Self.symbol("checkmark.circle.fill", .systemGreen)
            toolTip = "Concluído"
        case nil:
            spinner.setAnimating(false)
            image.isHidden = true
            toolTip = nil
        }
    }

    private static func symbol(_ name: String, _ color: NSColor) -> NSImage? {
        let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
    }
}
