import AppKit
import SwiftTerm

enum TabKind { case shell, claude, opencode, ask(String), resume(String)
    var command: String? {
        switch self {
        case .shell: return nil
        case .claude:
            let (skip, chrome) = MainActor.assumeIsolated { (Prefs.shared.skipPermissions, Prefs.shared.chrome) }
            return "claude" + (skip ? " --dangerously-skip-permissions" : "") + (chrome ? " --chrome" : "")
        case .ask(let q):
            // Companion app: a fresh Claude already asking the question.
            let quoted = "'" + q.replacingOccurrences(of: "'", with: "'\\''") + "'"
            return TabKind.claude.command! + " " + quoted
        case .resume(let sid): return TabKind.claude.command! + " --resume " + sid
        case .opencode: return "ocx opencode"
        }
    }
}

@MainActor
final class TabController: NSWindowController, NSWindowDelegate, LocalProcessTerminalViewDelegate {
    static var all: [TabController] = []

    let id = UUID().uuidString
    let term: LocalProcessTerminalView
    private let tabIndicator = StatusIndicator()
    private let barIndicator = StatusIndicator()
    private let modeButton = NSButton(frame: .zero)
    private(set) var agentState: AgentState?
    private var oscTitle = ""
    private var cols = 80, rows = 24
    private var shellName = "zsh"
    private var exited = false
    private let root = NSView()
    private let tint = NSView()
    private var backdropView: NSView?
    private var backdropKind: Backdrop?
    private var padL: NSLayoutConstraint!, padR: NSLayoutConstraint!
    private var padT: NSLayoutConstraint!, padB: NSLayoutConstraint!

    init(kind: TabKind, cwd: String? = nil) {
        let frame = NSRect(x: 0, y: 0, width: 740, height: 470)
        term = DropTerminalView(frame: frame)
        let win = DashiWindow(contentRect: frame,
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.tabbingMode = .preferred
        win.tabbingIdentifier = "dashi"
        root.frame = frame
        root.autoresizingMask = [.width, .height]
        win.contentView = root
        win.setContentSize(frame.size)
        root.wantsLayer = true
        tint.wantsLayer = true
        for v in [tint, term] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }
        NSLayoutConstraint.activate([
            tint.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            tint.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            tint.topAnchor.constraint(equalTo: root.topAnchor),
            tint.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        let guide = win.contentLayoutGuide as! NSLayoutGuide
        padL = term.leadingAnchor.constraint(equalTo: root.leadingAnchor)
        padR = root.trailingAnchor.constraint(equalTo: term.trailingAnchor)
        padT = term.topAnchor.constraint(equalTo: guide.topAnchor)
        padB = root.bottomAnchor.constraint(equalTo: term.bottomAnchor)
        NSLayoutConstraint.activate([padL, padR, padT, padB])
        win.minSize = NSSize(width: 320, height: 180)
        win.isReleasedWhenClosed = false
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        super.init(window: win)
        win.delegate = self

        term.processDelegate = self

        win.tab.accessoryView = tabIndicator
        installTitlebarAccessory(win)

        applyAppearance()
        start(kind: kind, cwd: cwd)
        Self.all.append(self)
        updateTitles()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func start(kind: TabKind, cwd: String?) {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        shellName = (shell as NSString).lastPathComponent
        var env = ProcessInfo.processInfo.environment
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        env["TERM_PROGRAM"] = "Dashi"
        env["DASHI_TAB"] = id
        if env["LANG"] == nil { env["LANG"] = "pt_BR.UTF-8" }
        env.removeValue(forKey: "ZUSHI_CLI")
        env.removeValue(forKey: "ZUSHI_TERMINAL")
        let envList = env.map { "\($0.key)=\($0.value)" }
        let dir = cwd ?? FileManager.default.homeDirectoryForCurrentUser.path
        term.startProcess(executable: shell, args: [], environment: envList,
                          execName: "-" + shellName, currentDirectory: dir)
        if let cmd = kind.command {
            // Typed ahead into the pty: the shell runs it once it is ready,
            // and you land back in the shell when the agent exits.
            term.send(txt: cmd + "\r")
        }
    }

    // MARK: titlebar button (new OpenCode tab) + status

    private func installTitlebarAccessory(_ win: NSWindow) {
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 28))

        let openCode = NSButton(frame: .zero)
        openCode.translatesAutoresizingMaskIntoConstraints = false
        openCode.bezelStyle = .inline
        openCode.isBordered = false
        openCode.image = NSImage(systemSymbolName: "terminal.fill",
                                 accessibilityDescription: "Nova aba com OpenCode")
        openCode.contentTintColor = .controlAccentColor
        openCode.toolTip = "Nova aba com OpenCode (⌘⌥T)"
        openCode.target = self
        openCode.action = #selector(openOpenCodeTab(_:))
        holder.addSubview(openCode)

        modeButton.translatesAutoresizingMaskIntoConstraints = false
        modeButton.bezelStyle = .inline
        modeButton.isBordered = false
        modeButton.contentTintColor = .controlAccentColor
        modeButton.target = self
        modeButton.action = #selector(toggleAppearance(_:))
        holder.addSubview(modeButton)

        holder.addSubview(barIndicator)
        NSLayoutConstraint.activate([
            openCode.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: 4),
            openCode.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
            openCode.widthAnchor.constraint(equalToConstant: 26),
            openCode.heightAnchor.constraint(equalToConstant: 26),
            modeButton.leadingAnchor.constraint(equalTo: openCode.trailingAnchor, constant: 2),
            modeButton.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
            modeButton.widthAnchor.constraint(equalToConstant: 26),
            modeButton.heightAnchor.constraint(equalToConstant: 26),
            barIndicator.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -10),
            barIndicator.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
        ])

        let vc = NSTitlebarAccessoryViewController()
        vc.view = holder
        vc.layoutAttribute = .trailing
        win.addTitlebarAccessoryViewController(vc)
    }

    /// Abre uma nova aba com `ocx opencode` já rodando no pty.
    @objc private func openOpenCodeTab(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.newOpenCodeTab(sender)
    }

    @objc private func toggleAppearance(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.toggleAppearance(sender)
    }

    // MARK: state

    var foregroundName: String? {
        guard let p = term.process, let pid = Proc.foregroundPid(fd: p.childfd) else { return nil }
        return Proc.name(pid: pid)
    }

    /// True when something other than the shell is in the foreground.
    var isBusy: Bool {
        guard let p = term.process, !exited, let pid = Proc.foregroundPid(fd: p.childfd) else { return false }
        return pid != p.shellPid
    }

    func refresh() {
        guard !exited else { return }
        var st = StatusStore.shared.state(for: id)
        if st != nil && !isBusy {
            // Agent quit without SessionEnd (crash, ^C twice): drop stale state.
            StatusStore.shared.clear(id)
            st = nil
        }
        if st != agentState {
            if st == .done, agentState == .working || agentState == .attention, Prefs.shared.finishSound {
                Sounds.play()
            }
            agentState = st
            tabIndicator.state = st
            barIndicator.state = st
        }
        updateTitles()
    }

    private func cleanedOSC() -> String {
        // Claude prefixes its title with a spinner / ✳; keep just the words.
        let s = oscTitle.drop { !$0.isLetter && !$0.isNumber }
        return String(s).trimmingCharacters(in: .whitespaces)
    }

    private func updateTitles() {
        guard let win = window else { return }
        let fg = foregroundName ?? shellName
        let busy = isBusy
        let osc = cleanedOSC()
        let tabTitle: String
        if busy && !osc.isEmpty { tabTitle = osc }
        else if busy { tabTitle = fg }
        else { tabTitle = "-" + shellName }

        var dirName = "~"
        if let p = term.process, let pid = Optional(Proc.foregroundPid(fd: p.childfd) ?? p.shellPid),
           let cwd = Proc.cwd(pid: pid) {
            dirName = (cwd as NSString).lastPathComponent
        }
        let full = "\(dirName) — \(tabTitle) — \(cols)×\(rows)"
        if win.title != full { win.title = full }
        if win.tab.title != tabTitle { win.tab.title = tabTitle }
    }

    // MARK: actions

    override func newWindowForTab(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.open(.claude, newWindow: false)
    }

    @objc func clearScrollback(_ sender: Any?) {
        term.feed(text: "\u{1b}[H\u{1b}[2J\u{1b}[3J")
        if !isBusy { term.send(txt: "\u{0c}") }
    }

    func applyAppearance() {
        guard let win = window else { return }
        let p = Prefs.shared, pal = p.palette
        let dark = p.isDark()
        modeButton.image = NSImage(systemSymbolName: dark ? "sun.max.fill" : "moon.fill",
                                   accessibilityDescription: dark ? "Modo claro" : "Modo escuro")
        modeButton.toolTip = dark ? "Mudar para modo claro (⌘⇧D)" : "Mudar para modo escuro (⌘⇧D)"
        Appearance.apply(to: term)

        let pad = CGFloat(p.padding)
        padL.constant = pad; padR.constant = max(2, pad - 2)
        padT.constant = max(2, pad / 2); padB.constant = max(2, pad / 2)

        let translucent = p.opacity < 0.999 || p.backdrop != .solid
        win.isOpaque = !translucent
        win.backgroundColor = translucent ? .clear : pal.bg
        win.hasShadow = true
        let alpha = p.backdrop == .solid ? p.opacity : min(p.opacity, 0.92)
        tint.layer?.backgroundColor = pal.bg.withAlphaComponent(alpha).cgColor

        let radius = p.effectiveCorner
        root.layer?.cornerRadius = translucent ? radius : 0
        root.layer?.masksToBounds = translucent

        if backdropKind != p.backdrop {
            backdropView?.removeFromSuperview()
            backdropView = nil
            switch p.backdrop {
            case .solid: break
            case .glass:
                let g = NSGlassEffectView()
                g.style = .clear
                backdropView = g
            case .frosted:
                let v = NSVisualEffectView()
                v.material = .hudWindow
                v.blendingMode = .behindWindow
                v.state = .active
                backdropView = v
            }
            if let b = backdropView {
                b.frame = root.bounds
                b.autoresizingMask = [.width, .height]
                root.addSubview(b, positioned: .below, relativeTo: tint)
            }
            backdropKind = p.backdrop
        }
        (backdropView as? NSGlassEffectView)?.cornerRadius = radius


        // Re-read -_cornerRadius and redraw the frame + shadow.
        win.contentView?.superview?.needsDisplay = true
        win.invalidateShadow()
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        true
    }

    func windowWillClose(_ notification: Notification) {
        if let p = term.process, p.running { term.terminate() }
        exited = true
        StatusStore.shared.clear(id)
        Self.all.removeAll { $0 === self }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        window?.makeFirstResponder(term)
    }

    // MARK: LocalProcessTerminalViewDelegate

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {
        cols = newCols; rows = newRows
        updateTitles()
    }

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
        oscTitle = title
        updateTitles()
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        exited = true
        StatusStore.shared.clear(id)
        window?.close()
    }
}
