import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var appearanceObs: NSKeyValueObservation?
    private var prefsSink: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = true
        Appearance.captureSystemCorner()
        Appearance.applyAppMode()
        buildMenu()
        prefsSink = Prefs.shared.objectWillChange.sink { _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self.restyle() } }
        }
        StatusStore.shared.start()
        Notifier.shared.setup()
        Sounds.syncHookFlag()
        // A companion menu bar app asks for the tab whose Claude is calling (object = DASHI_TAB id).
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("dev.kevyn.dashi.focusTab"), object: nil, queue: .main) { note in
            let id = note.object as? String
            MainActor.assumeIsolated {
                if let tab = TabController.all.first(where: { $0.id == id }) {
                    tab.window?.makeKeyAndOrderFront(nil)
                }
                NSApp.activate()
            }
        }
        // A companion app hands a question over (object = the text).
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("dev.kevyn.dashi.ask"), object: nil, queue: .main) { note in
            guard let q = note.object as? String, !q.isEmpty else { return }
            MainActor.assumeIsolated {
                self.askInChat(q)
                NSApp.activate()
            }
        }
        appearanceObs = NSApp.observe(\.effectiveAppearance) { _, _ in
            MainActor.assumeIsolated { TabController.all.forEach { $0.applyAppearance() } }
        }
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--ask"), i + 1 < args.count, !args[i + 1].isEmpty {
            askInChat(args[i + 1])
        } else if args.contains("--terminal") {
            open(.claude, newWindow: true)
        } else {
            ChatWindow.show()
        }
        if args.contains("--mosaic-agents") { ChatStore.shared.mosaicAgents = true; ChatStore.shared.mosaic = true }
        if args.contains("--trilha") { ChatStore.shared.trilha = true }
        if args.contains("--settings") { SettingsWindow.show(activate: !args.contains("--bg")) }
        if !args.contains("--bg") { NSApp.activate() }
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let dir = args[i + 1]
            let delay = args.firstIndex(of: "--delay").flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } ?? 1.5
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                MainActor.assumeIsolated {
                    for (n, w) in NSApp.windows.enumerated() where w.isVisible {
                        guard let v = w.contentView?.superview ?? w.contentView,
                              let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                        v.cacheDisplay(in: v.bounds, to: rep)
                        try? rep.representation(using: .png, properties: [:])?
                            .write(to: URL(fileURLWithPath: "\(dir)/win\(n).png"))
                    }
                    NSApp.terminate(nil)
                }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { ChatWindow.show() }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let busy = TabController.all.filter { $0.isBusy }
        let chats = ChatStore.shared.workingCount
        guard !busy.isEmpty || chats > 0 else { ChatStore.shared.saveNow(); ChatStore.shared.stopAll(); return .terminateNow }
        var parts: [String] = []
        if chats > 0 { parts.append("\(chats) conversa(s) trabalhando") }
        if !busy.isEmpty {
            let names = busy.compactMap { $0.foregroundName }
            parts.append("\(busy.count) aba(s) rodando: \(Array(Set(names)).sorted().joined(separator: ", "))")
        }
        let a = NSAlert()
        a.messageText = "Fechar o Bento?"
        a.informativeText = "Ainda tem " + parts.joined(separator: " e ") + "."
        a.addButton(withTitle: "Encerrar")
        a.addButton(withTitle: "Cancelar")
        guard a.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
        ChatStore.shared.saveNow(); ChatStore.shared.stopAll()
        return .terminateNow
    }

    // MARK: open

    func open(_ kind: TabKind, newWindow: Bool) {
        let host = (NSApp.keyWindow ?? NSApp.mainWindow).flatMap { w in
            TabController.all.first { $0.window === w }
        } ?? TabController.all.last { $0.window?.isVisible == true }
        let c = TabController(kind: kind)
        guard let win = c.window else { return }
        if !newWindow, let hw = host?.window {
            hw.addTabbedWindow(win, ordered: .above)
        } else if let hw = host?.window {
            win.setFrame(hw.frame, display: false)
            win.setFrameTopLeftPoint(win.cascadeTopLeft(from: NSPoint(x: hw.frame.minX, y: hw.frame.maxY)))
        } else if !win.setFrameUsingName("DashiMain") {
            win.center()
        }
        win.setFrameAutosaveName(TabController.all.count == 1 ? "DashiMain" : "")
        c.showWindow(nil)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(c.term)
    }

    @objc func newClaudeWindow(_ s: Any?) { open(.claude, newWindow: true) }
    @objc func newConversation(_ s: Any?) {
        ChatWindow.show(); ChatStore.shared.newConversation()
        NotificationCenter.default.post(name: Composer.focusNote, object: nil)
    }
    @objc func showConversations(_ s: Any?) { ChatWindow.show() }
    @objc func showTrilha(_ s: Any?) { ChatWindow.show(); ChatStore.shared.trilha = true }

    /// Pergunta vinda de outro app (notificação distribuída): conversa nova já perguntando.
    func askInChat(_ q: String) {
        ChatWindow.show()
        let c = ChatStore.shared.newConversation()
        c.send(q)
    }

    /// Abre a sessão de uma conversa no terminal (claude --resume).
    func openTerminalResume(session: String, cwd: String) {
        let c = TabController(kind: .resume(session), cwd: cwd)
        guard let win = c.window else { return }
        win.center()
        c.showWindow(nil)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(c.term)
    }
    @objc func newShellTab(_ s: Any?) { open(.shell, newWindow: false) }
    @objc func newClaudeTab(_ s: Any?) { open(.claude, newWindow: false) }
    @objc func newOpenCodeTab(_ s: Any?) { open(.opencode, newWindow: false) }

    // ⌘+ / ⌘- / ⌘0: no chat mexe no zoom das conversas, no terminal na fonte
    @objc func biggerFont(_ s: Any?) {
        if ChatWindow.isKey { Prefs.shared.chatZoom = min((Prefs.shared.chatZoom + 0.1) * 10, 20).rounded() / 10; return }
        Prefs.shared.fontSize = min(Prefs.shared.fontSize + 1, 32)
    }
    @objc func smallerFont(_ s: Any?) {
        if ChatWindow.isKey { Prefs.shared.chatZoom = max((Prefs.shared.chatZoom - 0.1) * 10, 7).rounded() / 10; return }
        Prefs.shared.fontSize = max(Prefs.shared.fontSize - 1, 8)
    }
    @objc func defaultFont(_ s: Any?) {
        if ChatWindow.isKey { Prefs.shared.chatZoom = 1; return }
        Prefs.shared.fontSize = 12
    }
    /// ⌘W: no chat conclui a conversa aberta (com desfazer), no terminal fecha a aba.
    @objc func closeCurrent(_ s: Any?) {
        if ChatWindow.isKey {
            if let c = ChatStore.shared.selected { ChatStore.shared.conclude(c) } else { ChatWindow.shared.window?.performClose(nil) }
            return
        }
        NSApp.keyWindow?.performClose(nil)
    }
    @objc func toggleMosaic(_ s: Any?) {
        ChatWindow.show()
        withAnimation(.easeInOut(duration: 0.3)) { ChatStore.shared.mosaic.toggle() }
    }
    @objc func openSettings(_ s: Any?) { SettingsWindow.show() }
    /// Alterna claro/escuro de verdade, ignorando o fixedDark do tema (botão ☀︎/☾).
    @objc func toggleAppearance(_ s: Any?) {
        let p = Prefs.shared
        let dark = !(p.darkMode ?? p.isDark())
        p.darkMode = dark
        p.mode = dark ? .dark : .light
    }
    private func restyle() {
        Appearance.applyAppMode()
        TabController.all.forEach { $0.applyAppearance() }
    }

    @objc func prevTab(_ s: Any?) { stepTab(-1) }
    @objc func nextTab(_ s: Any?) { stepTab(1) }
    private func stepTab(_ d: Int) {
        if ChatWindow.isKey {
            let list = ChatStore.shared.sorted
            guard !list.isEmpty else { return }
            let i = list.firstIndex { $0.id == ChatStore.shared.selectedId } ?? 0
            ChatStore.shared.select(list[(i + d + list.count) % list.count].id)
            return
        }
        if d < 0 { NSApp.keyWindow?.selectPreviousTab(nil) } else { NSApp.keyWindow?.selectNextTab(nil) }
    }

    @objc func selectTabNumber(_ s: NSMenuItem) {
        // no chat: ⌘1…⌘8 = conversa N da lista, ⌘9 = última
        if ChatWindow.isKey {
            let list = ChatStore.shared.sorted
            guard !list.isEmpty, s.tag == 9 || s.tag - 1 < list.count else { NSSound.beep(); return }
            ChatStore.shared.select((s.tag == 9 ? list[list.count - 1] : list[s.tag - 1]).id)
            return
        }
        guard let tabs = NSApp.keyWindow?.tabbedWindows ?? NSApp.keyWindow.map({ [$0] }),
              s.tag - 1 < tabs.count else { return }
        let w = s.tag == 9 ? tabs[tabs.count - 1] : tabs[s.tag - 1]
        w.makeKeyAndOrderFront(nil)
    }

    /// Jumps to the next tab whose agent is waiting for you.
    @objc func jumpToWaiting(_ s: Any?) {
        if let c = ChatStore.shared.sorted.first(where: { $0.state == .attention }) {
            ChatWindow.show(); ChatStore.shared.select(c.id); return
        }
        let waiting = TabController.all.filter { $0.agentState == .attention }
        guard !waiting.isEmpty else { NSSound.beep(); return }
        let cur = TabController.all.firstIndex { $0.window === NSApp.keyWindow } ?? -1
        let next = waiting.first { (TabController.all.firstIndex(of: $0) ?? 0) > cur } ?? waiting[0]
        next.window?.makeKeyAndOrderFront(nil)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleAppearance(_:)) {
            item.title = Prefs.shared.isDark() ? "Modo Claro" : "Modo Escuro"
        }
        if item.action == #selector(toggleMosaic(_:)) {
            item.title = ChatStore.shared.mosaic ? "Sair do Mosaico" : "Mosaico (agentes lado a lado)"
        }
        if item.action == #selector(jumpToWaiting(_:)) {
            return TabController.all.contains { $0.agentState == .attention } || ChatStore.shared.waitingCount > 0
        }
        return true
    }

    // MARK: menu

    private func buildMenu() {
        let main = NSMenu()
        func add(_ title: String, _ build: (NSMenu) -> Void) -> NSMenu {
            let m = NSMenu(title: title)
            build(m)
            let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            it.submenu = m
            main.addItem(it)
            return m
        }
        func item(_ m: NSMenu, _ t: String, _ a: Selector?, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command, tag: Int = 0) {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
            i.keyEquivalentModifierMask = mods
            i.tag = tag
            m.addItem(i)
        }

        _ = add("Bento") { m in
            item(m, "Sobre o Bento", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
            m.addItem(.separator())
            item(m, "Ajustes…", #selector(openSettings(_:)), ",")
            m.addItem(.separator())
            let services = NSMenuItem(title: "Serviços", action: nil, keyEquivalent: "")
            services.submenu = NSMenu(); NSApp.servicesMenu = services.submenu
            m.addItem(services)
            m.addItem(.separator())
            item(m, "Ocultar Bento", #selector(NSApplication.hide(_:)), "h")
            item(m, "Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            item(m, "Mostrar Tudo", #selector(NSApplication.unhideAllApplications(_:)))
            m.addItem(.separator())
            item(m, "Encerrar Bento", #selector(NSApplication.terminate(_:)), "q")
        }
        _ = add("Conversa") { m in
            item(m, "Nova Conversa", #selector(newConversation(_:)), "n")
            item(m, "Nova Conversa", #selector(newConversation(_:)), "t")
            m.items.last?.isHidden = true; m.items.last?.allowsKeyEquivalentWhenHidden = true
            item(m, "Mostrar Conversas", #selector(showConversations(_:)), "0", [.command, .option])
            item(m, "Trilha de Aprendizado", #selector(showTrilha(_:)), "l", [.command, .shift])
            m.addItem(.separator())
            item(m, "Ir para Conversa Esperando Você", #selector(jumpToWaiting(_:)), "j")
        }
        _ = add("Shell") { m in
            item(m, "Nova Janela com Claude", #selector(newClaudeWindow(_:)), "n", [.command, .option])
            item(m, "Nova Aba com Claude", #selector(newClaudeTab(_:)), "t", [.command, .control])
            m.addItem(.separator())
            item(m, "Nova Aba com Shell", #selector(newShellTab(_:)), "t", [.command, .shift])
            item(m, "Nova Aba com OpenCode", #selector(newOpenCodeTab(_:)), "t", [.command, .option])
            m.addItem(.separator())
            item(m, "Fechar", #selector(closeCurrent(_:)), "w")
        }
        _ = add("Editar") { m in
            item(m, "Desfazer", Selector(("undo:")), "z")
            m.addItem(.separator())
            item(m, "Copiar", #selector(NSText.copy(_:)), "c")
            item(m, "Colar", #selector(NSText.paste(_:)), "v")
            item(m, "Selecionar Tudo", #selector(NSText.selectAll(_:)), "a")
            m.addItem(.separator())
            item(m, "Buscar…", #selector(NSTextView.performFindPanelAction(_:)), "f", tag: 1)
            item(m, "Buscar Próximo", #selector(NSTextView.performFindPanelAction(_:)), "g", tag: 2)
            item(m, "Buscar Anterior", #selector(NSTextView.performFindPanelAction(_:)), "g", [.command, .shift], tag: 3)
            m.addItem(.separator())
            item(m, "Limpar Tela", #selector(TabController.clearScrollback(_:)), "k")
        }
        _ = add("Visualizar") { m in
            item(m, "Tamanho Padrão", #selector(defaultFont(_:)), "0")
            item(m, "Aumentar", #selector(biggerFont(_:)), "+")
            item(m, "Aumentar", #selector(biggerFont(_:)), "=")
            m.items.last?.isAlternate = false; m.items.last?.isHidden = true
            item(m, "Diminuir", #selector(smallerFont(_:)), "-")
            m.addItem(.separator())
            item(m, "Mosaico", #selector(toggleMosaic(_:)), "m", [.command, .shift])
            item(m, "Modo Escuro", #selector(toggleAppearance(_:)), "d", [.command, .shift])
            m.addItem(.separator())
            item(m, "Mostrar Barra de Abas", #selector(NSWindow.toggleTabBar(_:)), "t", [.command, .shift, .option])
            item(m, "Mostrar Todas as Abas", #selector(NSWindow.toggleTabOverview(_:)), "\\", [.command, .shift])
            item(m, "Entrar em Tela Cheia", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])
        }
        let win = add("Janela") { m in
            item(m, "Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m")
            item(m, "Zoom", #selector(NSWindow.performZoom(_:)))
            m.addItem(.separator())
            item(m, "Mostrar Aba Anterior", #selector(prevTab(_:)), "[", [.command, .shift])
            item(m, "Mostrar Próxima Aba", #selector(nextTab(_:)), "]", [.command, .shift])
            item(m, "Mover Aba para Nova Janela", #selector(NSWindow.moveTabToNewWindow(_:)))
            item(m, "Juntar Todas as Janelas", #selector(NSWindow.mergeAllWindows(_:)))
            m.addItem(.separator())
            for n in 1...9 { item(m, "Aba \(n)", #selector(selectTabNumber(_:)), "\(n)", tag: n); m.items.last?.isHidden = true; m.items.last?.allowsKeyEquivalentWhenHidden = true }
            m.addItem(.separator())
            item(m, "Trazer Tudo para a Frente", #selector(NSApplication.arrangeInFront(_:)))
        }
        NSApp.windowsMenu = win
        NSApp.mainMenu = main
    }
}
