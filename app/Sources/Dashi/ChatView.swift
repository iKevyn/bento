import SwiftUI
import UniformTypeIdentifiers

// MARK: - cores (arroz e laca)

struct Pal {
    let dark: Bool
    /// cor do ingrediente da conversa selecionada (claro, escuro); nil = laca do Bento
    var tint: (UInt32, UInt32)? = nil
    private func col(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
    private func c(_ l: UInt32, _ d: UInt32) -> Color { col(dark ? d : l) }
    /// mistura a por cima de b (t = quanto de a)
    private func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xff) }
        func m(_ s: UInt32) -> UInt32 { UInt32((ch(a, s) * t + ch(b, s) * (1 - t)).rounded()) << s }
        return m(16) | m(8) | m(0)
    }
    private var accent: UInt32 { tint.map { dark ? $0.1 : $0.0 } ?? (dark ? 0xe0604a : 0xc2412d) }
    /// fundo com um pinguinho da cor do ingrediente
    private func wash(_ l: UInt32, _ d: UInt32, _ t: Double) -> Color {
        let base = dark ? d : l
        return tint == nil ? col(base) : col(mix(accent, base, t))
    }
    var win: Color { wash(0xfffaf2, 0x1d1512, dark ? 0.05 : 0.035) }
    var side: Color { wash(0xf8f0e4, 0x181110, dark ? 0.07 : 0.06) }
    var panel: Color { wash(0xffffff, 0x2a201b, dark ? 0.04 : 0.0) }
    var panel2: Color { wash(0xf3ebdf, 0x33271f, dark ? 0.06 : 0.06) }
    var line: Color { wash(0xeadfce, 0x3a2d27, 0.08) }
    var ink: Color { c(0x2a1d17, 0xf4eadf) }
    var mute: Color { c(0x8a7768, 0xa8968a) }
    var lacca: Color { col(accent) }
    var euBubble: Color { tint == nil ? c(0xc2412d, 0xb83a27) : col(dark ? mix(tint!.1, 0x000000, 0.82) : tint!.0) }
    var laccaSoft: Color { tint == nil ? c(0xf7e1db, 0x4a2620) : col(mix(accent, dark ? 0x1d1512 : 0xffffff, dark ? 0.28 : 0.16)) }
    var ok: Color { c(0x3f8f5a, 0x6cc28a) }
    var okSoft: Color { c(0xe1f0e5, 0x22362a) }
    var amber: Color { c(0xc98a1b, 0xe0a83c) }
    var add: Color { c(0xe4f3e8, 0x1f3326) }
    var del: Color { c(0xfbe4df, 0x44231d) }
}

/// Estado de tela (sem @State: o CommandLineTools não tem o plugin de macros).
@MainActor
final class ChatUI: ObservableObject {
    @Published var draft = ""
    @Published var search = ""
    @Published var filter = 0
    @Published var open: Set<String> = []
    @Published var renaming: String?
    @Published var renameText = ""
    var persist = true
    @Published var showSteps = UserDefaults.standard.object(forKey: "bentoSteps") as? Bool ?? true {
        didSet { if persist { UserDefaults.standard.set(showSteps, forKey: "bentoSteps") } }
    }
    @Published var focusStep: String?
    /// mosaico: mouse em cima do quadro
    @Published var hover = false
    /// balão com o mouse em cima (botão de citar)
    @Published var hoverBubble: String?
    /// citação que vai junto com a próxima mensagem
    @Published var quote: String?
}

// MARK: - frasezinhas do Claude enquanto pensa

enum Thinking {
    static let verbs = ["Accomplishing", "Actualizing", "Baking", "Booping", "Brewing", "Calculating", "Cerebrating",
        "Channelling", "Churning", "Clauding", "Coalescing", "Cogitating", "Combobulating", "Computing", "Concocting",
        "Conjuring", "Considering", "Contemplating", "Cooking", "Crafting", "Crunching", "Deciphering", "Deliberating",
        "Discombobulating", "Divining", "Elucidating", "Envisioning", "Fermenting", "Finagling", "Flibbertigibbeting",
        "Forging", "Frolicking", "Generating", "Germinating", "Hatching", "Herding", "Honking", "Hustling", "Ideating",
        "Imagining", "Incubating", "Inferring", "Jiving", "Manifesting", "Marinating", "Meandering", "Moseying",
        "Mulling", "Musing", "Noodling", "Percolating", "Perusing", "Philosophising", "Pondering", "Pontificating",
        "Processing", "Puttering", "Puzzling", "Reticulating", "Ruminating", "Schlepping", "Shimmying", "Simmering",
        "Smooshing", "Spelunking", "Spinning", "Stewing", "Synthesizing", "Thinking", "Tinkering", "Transmuting",
        "Unfurling", "Unravelling", "Vibing", "Wandering", "Whirring", "Wibbling", "Wrangling", "Zigzagging"]

    /// Troca a cada ~3s; cada conversa tem sua sequência.
    static func phrase(_ seed: String, _ t: Double) -> String {
        let slot = Int(t / 3.2)
        var h = 5381
        for b in seed.utf8.prefix(16) { h = (h &* 33) &+ Int(b) }
        let i = abs((h &+ slot &* 7919) % verbs.count)
        return verbs[i] + "…"
    }
}

struct ThinkingText: View {
    let seed: String
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.8)) { ctx in
            Text(Thinking.phrase(seed, ctx.date.timeIntervalSinceReferenceDate))
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.3), value: Thinking.phrase(seed, ctx.date.timeIntervalSinceReferenceDate))
        }
    }
}

private let hourFmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()
private func whenText(_ d: Date) -> String {
    let cal = Calendar.current
    if cal.isDateInToday(d) { return hourFmt.string(from: d) }
    if cal.isDateInYesterday(d) { return "ontem" }
    let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR"); f.dateFormat = "dd/MM"
    return f.string(from: d)
}

// MARK: - raiz

/// tamanho de fonte com o zoom do chat
@MainActor func Z(_ v: CGFloat) -> CGFloat { v * CGFloat(Prefs.shared.chatZoom) }

struct ChatRoot: View {
    @ObservedObject var prefs = Prefs.shared
    @ObservedObject var store = ChatStore.shared
    @StateObject var ui = ChatUI()
    @Environment(\.colorScheme) var scheme

    var body: some View {
        let p = Pal(dark: scheme == .dark, tint: store.selected?.sushi.tint)
        if store.mosaic {
            MosaicView(store: store, p: p)
                .id(prefs.chatZoom)
                .background(p.win)
                .ignoresSafeArea()
        } else {
            classic(p)
        }
    }

    @ViewBuilder func classic(_ p: Pal) -> some View {
        HStack(spacing: 0) {
            Sidebar(store: store, ui: ui, p: p)
                .frame(width: 290)
            Rectangle().fill(p.line).frame(width: 1)
            if store.trilha {
                TrilhaView(p: p)
            } else if let c = store.selected {
                ChatPane(c: c, ui: ui, p: p).id(c.id)
            } else {
                VStack(spacing: 14) {
                    SushiView(sushi: Sushi.byId("onigiri")).frame(width: 64, height: 58)
                    Text("Nenhuma conversa aberta").foregroundStyle(p.mute)
                    Button("Nova conversa") { store.newConversation() }
                        .buttonStyle(Pill(p: p, primary: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(p.win)
            }
        }
        .id(prefs.chatZoom)
        .background(p.win)
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: store.selectedId)
    }
}

struct Pill: ButtonStyle {
    let p: Pal
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: Z(12.5), weight: .semibold))
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(primary ? p.lacca : p.panel2))
            .foregroundStyle(primary ? Color.white : p.ink)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

// MARK: - lista de conversas

struct Sidebar: View {
    @ObservedObject var store: ChatStore
    @ObservedObject var ui: ChatUI
    let p: Pal

    var list: [Conversation] {
        store.sorted.filter { c in
            switch ui.filter {
            case 1: return c.state == .attention
            case 2: return c.state == .working
            default: return true
            }
        }.filter { ui.search.isEmpty || $0.title.localizedCaseInsensitiveContains(ui.search) || $0.folderName.localizedCaseInsensitiveContains(ui.search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Bento").font(.system(size: Z(21), weight: .bold)).foregroundStyle(p.ink)
                Spacer()
                circleButton("terminal", "Terminal puro (⌘⇧T)", primary: false) {
                    (NSApp.delegate as? AppDelegate)?.open(.shell, newWindow: true)
                }
                circleButton("graduationcap", "Trilha: o que tu aprendeu (⌘⇧L)", primary: store.trilha) {
                    withAnimation(.easeInOut(duration: 0.3)) { store.trilha.toggle() }
                }
                circleButton("square.grid.2x2", "Mosaico: agentes lado a lado (⌘⇧M)", primary: false) {
                    withAnimation(.easeInOut(duration: 0.3)) { store.mosaic = true }
                }
                circleButton("plus", "Nova conversa (⌘N)", primary: true) { store.newConversation() }
            }
            .padding(.horizontal, 16).padding(.top, 40).padding(.bottom, 10)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(p.mute).font(.system(size: Z(12)))
                TextField("Buscar conversas", text: $ui.search).textFieldStyle(.plain).foregroundStyle(p.ink)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(p.panel2))
            .padding(.horizontal, 14).padding(.bottom, 10)

            HStack(spacing: 6) {
                ForEach(Array(["Todas", "Esperando", "Trabalhando"].enumerated()), id: \.offset) { i, t in
                    Text(t).font(.system(size: Z(12)))
                        .padding(.horizontal, 11).padding(.vertical, 4)
                        .fixedSize()
                        .background(Capsule().fill(ui.filter == i ? p.ink : p.panel2))
                        .foregroundStyle(ui.filter == i ? p.win : p.mute)
                        .onTapGesture { ui.filter = i }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(list) { c in
                        SwipeRow(id: c.id, p: p, onConclude: { store.conclude(c) }) {
                            ConvRow(c: c, ui: ui, p: p, selected: store.selectedId == c.id)
                        }
                        .onTapGesture { store.select(c.id) }
                        .contextMenu { menu(c) }
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                        if !c.agents.isEmpty && (store.selectedId == c.id || c.agents.contains { $0.status == .running }) {
                            SidebarAgents(c: c, p: p)
                        }
                    }
                    if list.isEmpty {
                        Text(ui.filter == 0 ? "Nenhuma conversa ainda" : "Nada por aqui")
                            .font(.system(size: Z(12.5))).foregroundStyle(p.mute).padding(.top, 30)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 10)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: list.map(\.id))
            }
            .overlay(alignment: .bottom) {
                if let u = store.undoConv {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(p.ok)
                        Text("\(u.title) concluída").font(.system(size: Z(12.5))).foregroundStyle(p.ink).lineLimit(1)
                        Spacer(minLength: 4)
                        Button("Desfazer") { withAnimation(.spring(response: 0.35)) { store.undoConclude() } }
                            .buttonStyle(.plain).font(.system(size: Z(12.5), weight: .semibold)).foregroundStyle(p.lacca)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Capsule().fill(p.panel).shadow(color: .black.opacity(0.18), radius: 12, y: 4))
                    .overlay(Capsule().stroke(p.line, lineWidth: 1))
                    .padding(.horizontal, 12).padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.undoConv?.id)
        }
        .background(p.side)
    }

    @ViewBuilder func menu(_ c: Conversation) -> some View {
        Button("Renomear") { ui.renameText = c.title; ui.renaming = c.id }
        Button("Mostrar pasta no Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: c.cwd)) }
        if let s = c.sessionId {
            Button("Continuar no terminal") {
                (NSApp.delegate as? AppDelegate)?.openTerminalResume(session: s, cwd: c.cwd)
            }
        }
        Button("Concluir") { withAnimation { store.conclude(c) } }
        Divider()
        Button("Apagar conversa", role: .destructive) { store.delete(c) }
    }

    func circleButton(_ sym: String, _ help: String, primary: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: sym).font(.system(size: Z(13), weight: .semibold))
                .frame(width: 32, height: 32)
                .background(Circle().fill(primary ? p.lacca : p.panel2))
                .foregroundStyle(primary ? Color.white : p.ink)
        }
        .buttonStyle(.plain).help(help)
    }
}

struct Avatar: View {
    @ObservedObject var c: Conversation
    let p: Pal
    var size: CGFloat = 46
    var ringBg: Color

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle().fill(p.panel2).frame(width: size, height: size)
                .overlay(SushiView(sushi: c.sushi, animating: c.state == .working, hopping: hopping)
                    .frame(width: size * 0.62, height: size * 0.58))
            if let col = dotColor {
                Circle().fill(col).frame(width: size * 0.27, height: size * 0.27)
                    .overlay(Circle().stroke(ringBg, lineWidth: 2))
            }
        }
    }

    /// terminou sem você ver, ou está esperando: o bichinho fica pulando
    var hopping: Bool { c.state == .attention || (c.state != .working && c.unread) || c.state == .done }

    var dotColor: Color? {
        switch c.state {
        case .working: return p.amber
        case .attention: return p.lacca
        case .done: return p.ok
        case .idle: return nil
        }
    }
}

struct ConvRow: View {
    @ObservedObject var c: Conversation
    @ObservedObject var ui: ChatUI
    let p: Pal
    let selected: Bool

    var body: some View {
        HStack(spacing: 11) {
            Avatar(c: c, p: p, ringBg: selected ? p.panel : p.side)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    if ui.renaming == c.id {
                        TextField("Nome", text: $ui.renameText, onCommit: {
                            let t = ui.renameText.trimmingCharacters(in: .whitespaces)
                            if !t.isEmpty { c.title = t; c.renamed = true; ChatStore.shared.saveSoon() }
                            ui.renaming = nil
                        }).textFieldStyle(.plain).font(.system(size: Z(13.5), weight: .semibold))
                    } else {
                        Text(c.title).font(.system(size: Z(13.5), weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(whenText(c.updated)).font(.system(size: Z(11.5), weight: c.unread ? .semibold : .regular))
                        .foregroundStyle(c.unread || c.state == .attention ? p.lacca : p.mute)
                }
                HStack(spacing: 6) {
                    Group {
                        if c.state == .working { ThinkingText(seed: c.id).foregroundStyle(p.amber) }
                        else { Text(c.preview).foregroundStyle(p.mute) }
                    }
                    .font(.system(size: Z(12.5))).lineLimit(1)
                    Spacer(minLength: 0)
                    if c.pendingAsks > 0 {
                        Text("\(c.pendingAsks)").font(.system(size: Z(11), weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
                            .background(Capsule().fill(p.lacca))
                    } else if c.state == .done || c.unread {
                        Image(systemName: "checkmark").font(.system(size: Z(11), weight: .bold)).foregroundStyle(p.ok)
                    }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(selected ? p.panel : .clear))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? p.line : .clear, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

// MARK: - conversa aberta

enum ChatRow: Identifiable {
    case user(ChatItem)
    case claude([ChatItem])
    case note(ChatItem)
    var id: String {
        switch self {
        case .user(let i), .note(let i): return i.id
        case .claude(let g): return "g" + (g.first?.id ?? "")
        }
    }
}

struct ChatPane: View {
    @ObservedObject var c: Conversation
    @ObservedObject var ui: ChatUI
    let p: Pal
    var tile = false
    /// mosaico: número do atalho (⌘1…⌘6)
    var key: Int? = nil

    var rows: [ChatRow] {
        var out: [ChatRow] = []
        var group: [ChatItem] = []
        func flush() { if !group.isEmpty { out.append(.claude(group)); group = [] } }
        for it in c.items {
            switch it.kind {
            case .user: flush(); out.append(.user(it))
            case .note: flush(); out.append(.note(it))
            default:
                if it.kind == .text && it.text.isEmpty && !it.live { continue }
                group.append(it)
            }
        }
        flush()
        return out
    }

    var typing: Bool {
        guard c.state == .working else { return false }
        if let last = c.items.last, last.kind == .text, last.live, !last.text.isEmpty { return false }
        return true
    }

    var tools: [ChatItem] { c.items.filter { $0.kind == .tool } }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(tile ? Color.clear : p.line).frame(height: 1)
            GeometryReader { geo in
                // o painel só aparece se sobrar espaço pro chat respirar
                let side = geo.size.width >= 1000 ? 280.0 : 250.0
                let fits = geo.size.width - side >= 470
                HStack(spacing: 0) {
                    chatColumn
                    if ui.showSteps && !tools.isEmpty && fits {
                        Rectangle().fill(p.line).frame(width: 1)
                        StepsPanel(c: c, ui: ui, p: p).frame(width: side)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
        }
        .background(p.win)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for pr in providers {
                _ = pr.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { MainActor.assumeIsolated { ui.draft += (ui.draft.isEmpty || ui.draft.hasSuffix(" ") ? "" : " ") + url.path } }
                }
            }
            return true
        }
    }

    var days: [DaySection] { Conversa.build(c.items) }

    /// o Claude já pegou a mensagem: tem coisa dele depois dela
    func read(_ g: [ChatItem]) -> Bool {
        guard let last = g.last, let i = c.items.firstIndex(where: { $0.id == last.id }) else { return false }
        return c.items[(i + 1)...].contains { $0.kind != .user && $0.kind != .note }
    }

    var pendingAsk: ChatItem? { c.items.last { $0.kind == .ask && $0.answer == nil && $0.requestId != nil } }

    var chatColumn: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4, pinnedViews: [.sectionHeaders]) {
                        if c.items.isEmpty { empty }
                        ForEach(days) { d in
                            Section {
                                ForEach(d.rows) { r in rowView(r).id(r.id) }
                            } header: {
                                DiaPill(date: d.date, p: p)
                            }
                        }
                        if typing { DotsBubble(c: c, p: p) }
                        Color.clear.frame(height: 4).id("fim")
                    }
                    .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 8)
                }
                .background(MascotWallpaper(sushiId: c.sushiId, dark: p.dark).equatable())
                .onAppear { proxy.scrollTo("fim", anchor: .bottom) }
                .onChange(of: c.items) { _, _ in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("fim", anchor: .bottom) } }
                .onChange(of: typing) { _, _ in proxy.scrollTo("fim", anchor: .bottom) }
            }
            if let a = pendingAsk, let o = a.options, !o.isEmpty {
                QuickReplies(ask: a, c: c, p: p)
            }
            Composer(c: c, ui: ui, p: p)
        }
        .animation(.easeOut(duration: 0.2), value: pendingAsk?.id)
    }

    var header: some View {
        HStack(spacing: 12) {
            Avatar(c: c, p: p, size: tile ? 30 : 40, ringBg: p.win)
            if tile {
                tileTitle
                Spacer(minLength: 6)
                tileBadge
            } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(c.title).font(.system(size: Z(15), weight: .bold)).foregroundStyle(p.ink).lineLimit(1)
                Group {
                    if c.state == .working {
                        HStack(spacing: 5) {
                            Circle().fill(p.amber).frame(width: 6, height: 6)
                                .phaseAnimator([1.0, 0.3]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.5) }
                            Text("digitando…")
                        }
                    } else { Text(statusText) }
                }
                .font(.system(size: Z(12))).foregroundStyle(statusColor)
            }
            Spacer()
            }
            if !tile || c.items.isEmpty {
            Button {
                guard c.items.isEmpty else { NSWorkspace.shared.open(URL(fileURLWithPath: c.cwd)); return }
                let panel = NSOpenPanel()
                panel.canChooseDirectories = true; panel.canChooseFiles = false
                panel.directoryURL = URL(fileURLWithPath: c.cwd)
                panel.prompt = "Usar pasta"
                if panel.runModal() == .OK, let u = panel.url { c.setFolder(u.path) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "folder").font(.system(size: Z(11)))
                    Text(c.folderName).lineLimit(1)
                    if c.items.isEmpty { Image(systemName: "chevron.down").font(.system(size: Z(8), weight: .bold)) }
                }
                .chip(p)
            }
            .buttonStyle(.plain)
            .help(c.items.isEmpty ? "Escolher a pasta dessa conversa" : c.cwd)
            effortMenu
            }
            if tile, let key {
                Text("⌘\(key)").font(.system(size: Z(11), weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(p.dark ? 0.08 : 0.55)))
                    .foregroundStyle(p.mute)
            }
            if !tile, let m = c.model { Text(m.replacingOccurrences(of: "claude-", with: "").replacingOccurrences(of: "-", with: " ").capitalized).chip(p) }
            if !tile && !tools.isEmpty {
                Button { withAnimation(.easeOut(duration: 0.2)) { ui.showSteps.toggle() } } label: {
                    Image(systemName: "sidebar.right").font(.system(size: Z(13)))
                        .foregroundStyle(ui.showSteps ? p.lacca : p.mute)
                        .frame(width: 30, height: 26)
                        .background(Capsule().fill(p.panel2))
                }
                .buttonStyle(.plain).help(ui.showSteps ? "Esconder passos" : "Mostrar passos")
            }
        }
        .padding(.horizontal, tile ? 14 : 20).padding(.top, tile ? 10 : 30).padding(.bottom, tile ? 10 : 10)
        .background(tile ? p.laccaSoft : Color.clear)
    }

    /// quadro do mosaico: cliente pequeno em cima, tarefa grande embaixo ("Cliente · tarefa")
    @ViewBuilder var tileTitle: some View {
        if let r = c.title.range(of: " · ") {
            VStack(alignment: .leading, spacing: 0) {
                Text(c.title[..<r.lowerBound].uppercased())
                    .font(.system(size: Z(10.5), weight: .heavy)).tracking(0.6).foregroundStyle(p.lacca).lineLimit(1)
                Text(c.title[r.upperBound...].prefix(1).uppercased() + c.title[r.upperBound...].dropFirst())
                    .font(.system(size: Z(15.5), weight: .bold)).foregroundStyle(p.ink).lineLimit(1)
            }
        } else {
            Text(c.title).font(.system(size: Z(15.5), weight: .bold)).foregroundStyle(p.ink).lineLimit(1)
        }
    }

    /// estado do agente direto no quadro
    @ViewBuilder var tileBadge: some View {
        switch c.state {
        case .working:
            ThinkingText(seed: c.id).font(.system(size: Z(11.5), weight: .semibold)).lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(p.dark ? 0.08 : 0.6)))
                .foregroundStyle(p.mute)
        case .attention:
            Label("precisa de você", systemImage: "hand.raised.fill").font(.system(size: Z(11.5), weight: .bold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(p.amber)).foregroundStyle(.white)
        case .done:
            Label("terminou", systemImage: "checkmark").font(.system(size: Z(11.5), weight: .bold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(p.ok)).foregroundStyle(.white)
        case .idle:
            EmptyView()
        }
    }

    static let efforts: [(id: String?, name: String)] = [
        ("low", "Baixo"), ("medium", "Médio"), ("high", "Alto"), ("xhigh", "Muito alto"), ("max", "Máximo")]

    var effortMenu: some View {
        Menu {
            ForEach(Array(Self.efforts.enumerated()), id: \.offset) { _, e in
                Button { c.setEffort(e.id) } label: {
                    if (c.effort ?? "medium") == e.id { Label(e.name, systemImage: "checkmark") } else { Text(e.name) }
                }
            }
            Divider()
            Text("Vale a partir da próxima mensagem")
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "brain").font(.system(size: Z(11)))
                Text(Self.efforts.first { $0.id == (c.effort ?? "medium") }?.name ?? "Médio")
            }
            .chip(p)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("Nível de raciocínio")
    }

    var statusText: String {
        switch c.state {
        case .working: return "digitando…"
        case .attention: return "esperando você"
        default: return c.isRunning ? "online" : "pronto pra conversar"
        }
    }
    var statusColor: Color {
        switch c.state {
        case .working: return p.amber
        case .attention: return p.lacca
        default: return c.isRunning ? p.ok : p.mute
        }
    }

    var empty: some View {
        VStack(spacing: 10) {
            SushiView(sushi: c.sushi).frame(width: 70, height: 64)
            Text("Oi! Eu sou o \(c.sushi.name).").font(.system(size: Z(15), weight: .semibold)).foregroundStyle(p.ink)
            Text("Vou trabalhar na pasta \(c.folderName). Clica nela ali em cima pra trocar antes de começar.")
                .font(.system(size: Z(12.5))).foregroundStyle(p.mute).multilineTextAlignment(.center).frame(maxWidth: 340)
        }
        .frame(maxWidth: .infinity).padding(.top, 90)
    }

    @ViewBuilder func rowView(_ r: CRow) -> some View {
        switch r {
        case .user(let g):
            HStack { Spacer(minLength: 120); UserGroup(items: g, read: read(g), p: p) }.padding(.top, 10)
        case .note(let it):
            Text(it.text).font(.system(size: Z(11.5))).foregroundStyle(p.mute)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .background(Capsule().fill(p.panel2))
                .frame(maxWidth: .infinity).padding(.vertical, 6)
        case .steps(let tools):
            StepsLine(tools: tools, ui: ui, p: p)
        case .claude(let bits):
            ClaudeGroup(bits: bits, c: c, ui: ui, p: p).padding(.top, 6)
        }
    }

    struct Segment { var id: String; var item: ChatItem?; var tools: [ChatItem] }
    static func segments(_ g: [ChatItem]) -> [Segment] {
        var out: [Segment] = []
        for it in g {
            if it.kind == .tool {
                if let l = out.last, !l.tools.isEmpty { out[out.count - 1].tools.append(it) }
                else { out.append(Segment(id: "s" + it.id, item: nil, tools: [it])) }
            } else {
                out.append(Segment(id: it.id, item: it, tools: []))
            }
        }
        return out
    }

    @ViewBuilder func itemView(_ it: ChatItem) -> some View {
        switch it.kind {
        case .text: ClaudeBubble(it: it, p: p)
        case .tool: ToolCard(it: it, ui: ui, p: p)
        case .ask: AskCard(it: it, c: c, p: p)
        default: EmptyView()
        }
    }
}

extension View {
    func chip(_ p: Pal) -> some View {
        self.font(.system(size: Z(11.5), design: .monospaced))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(p.panel2))
            .foregroundStyle(p.mute)
    }
}

// MARK: - balões

struct UserBubble: View {
    let it: ChatItem
    let p: Pal
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(it.text).font(.system(size: Z(13.5))).textSelection(.enabled)
            Text(hourFmt.string(from: it.date) + "  ✓✓").font(.system(size: Z(10.5))).opacity(0.65)
        }
        .padding(.horizontal, 13).padding(.top, 8).padding(.bottom, 6)
        .background(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 18, bottomTrailingRadius: 6, topTrailingRadius: 18).fill(p.euBubble))
        .foregroundStyle(.white)
    }
}

struct ClaudeBubble: View {
    let it: ChatItem
    let p: Pal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(Self.split(it.text).enumerated()), id: \.offset) { _, part in
                if part.code {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(part.text).font(.system(size: Z(12), design: .monospaced)).foregroundStyle(p.ink)
                            .textSelection(.enabled).padding(10)
                    }
                    .background(RoundedRectangle(cornerRadius: 10).fill(p.panel2))
                } else {
                    Text(Self.md(part.text)).font(.system(size: Z(13.5))).foregroundStyle(p.ink)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !it.live {
                Text(hourFmt.string(from: it.date)).font(.system(size: Z(10.5))).foregroundStyle(p.mute)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 13).padding(.top, 8).padding(.bottom, 6)
        .frame(maxWidth: 620, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 18).fill(p.panel))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(p.line, lineWidth: 1))
    }

    static func split(_ s: String) -> [(code: Bool, text: String)] {
        var out: [(Bool, String)] = []
        let parts = s.components(separatedBy: "```")
        for (i, part) in parts.enumerated() {
            if i % 2 == 1 {
                var lines = part.components(separatedBy: "\n")
                if let f = lines.first, !f.contains(" "), lines.count > 1 { lines.removeFirst() }
                let code = lines.joined(separator: "\n").trimmingCharacters(in: .newlines)
                if !code.isEmpty { out.append((true, code)) }
            } else {
                let t = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append((false, t)) }
            }
        }
        if out.isEmpty { out.append((false, s.isEmpty ? " " : s)) }
        return out
    }

    static func md(_ s: String) -> AttributedString {
        // títulos e listas viram texto simples com negrito; o resto é markdown inline
        let lines = s.components(separatedBy: "\n").map { l -> String in
            var t = l
            if let r = t.range(of: "^#{1,6} ", options: .regularExpression) { t = "**" + t[r.upperBound...] + "**" }
            if let r = t.range(of: "^(\\s*)[-*] ", options: .regularExpression) { t = t[r].replacingOccurrences(of: "-", with: "•").replacingOccurrences(of: "*", with: "•") + t[r.upperBound...] }
            return t
        }
        let joined = lines.joined(separator: "\n")
        return (try? AttributedString(markdown: joined, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(joined)
    }
}

struct TypingBubble: View {
    @ObservedObject var c: Conversation
    let p: Pal
    var body: some View {
        HStack(spacing: 8) {
            SushiView(sushi: c.sushi, animating: true).frame(width: 17, height: 16)
            ThinkingText(seed: c.id).font(.system(size: Z(12.5), weight: .medium)).foregroundStyle(p.amber)
            TimelineView(.animation(minimumInterval: 1.0 / 15)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(spacing: 3) {
                    ForEach(0..<3) { i in
                        let ph = sin((t * 2 * .pi / 1.2) - Double(i) * 0.6)
                        Circle().fill(p.mute).frame(width: 5, height: 5)
                            .opacity(0.35 + max(0, ph) * 0.65).offset(y: -max(0, ph) * 2)
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 18).fill(p.panel))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(p.line, lineWidth: 1))
        .padding(.leading, 36).padding(.top, 6)
    }
}

// MARK: - anexos (o que o Claude fez)

struct ToolCard: View {
    let it: ChatItem
    @ObservedObject var ui: ChatUI
    let p: Pal

    var hasBody: Bool { (it.body?.isEmpty == false) || (it.result?.isEmpty == false) }
    var isOpen: Bool { ui.open.contains(it.id) }

    var icon: String {
        switch it.toolName ?? "" {
        case "Bash": return "terminal"
        case "Read": return "doc.text"
        case "Edit", "MultiEdit": return "pencil"
        case "Write": return "doc.badge.plus"
        case "Grep", "Glob": return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        case "Task", "Agent": return "person.2"
        case "TodoWrite": return "checklist"
        default: return "wrench.and.screwdriver"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: Z(13))).foregroundStyle(p.ink)
                    .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 10).fill(p.panel2))
                VStack(alignment: .leading, spacing: 1) {
                    Text(it.title ?? "Ferramenta").font(.system(size: Z(13), weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    if let d = it.detail {
                        Text(d.oneLine).font(.system(size: Z(11.5), design: .monospaced)).foregroundStyle(p.mute).lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 8)
                status
                if hasBody {
                    Image(systemName: "chevron.down").font(.system(size: Z(9), weight: .bold)).foregroundStyle(p.mute)
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .contentShape(Rectangle())
            .onTapGesture {
                guard hasBody else { return }
                withAnimation(.easeOut(duration: 0.18)) {
                    if isOpen { ui.open.remove(it.id) } else { ui.open.insert(it.id) }
                }
            }
            if isOpen {
                Rectangle().fill(p.line).frame(height: 1)
                if let b = it.body, !b.isEmpty { CodeLines(text: b, p: p, diff: true) }
                if let r = it.result, !r.isEmpty, !(it.toolName == "Edit" || it.toolName == "Write" || it.toolName == "TodoWrite") || it.isError {
                    CodeLines(text: String(r.prefix(3000)), p: p, diff: false).background(p.panel2)
                }
            }
        }
        .frame(minWidth: 360, maxWidth: 620, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 16).fill(p.panel))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(p.line, lineWidth: 1))
    }

    @ViewBuilder var status: some View {
        if !it.finished {
            ProgressView().controlSize(.small).scaleEffect(0.7)
        } else if it.isError {
            Text("erro").font(.system(size: Z(11), weight: .semibold)).foregroundStyle(p.lacca)
                .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(p.laccaSoft))
        } else {
            Image(systemName: "checkmark").font(.system(size: Z(10), weight: .bold)).foregroundStyle(p.ok)
                .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(p.okSoft))
        }
    }
}

struct CodeLines: View {
    let text: String
    let p: Pal
    let diff: Bool
    var body: some View {
        let lines = text.components(separatedBy: "\n").prefix(120)
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                    Text(l.isEmpty ? " " : l)
                        .font(.system(size: Z(11.5), design: .monospaced)).foregroundStyle(p.ink)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(diff && l.hasPrefix("+") ? p.add : diff && l.hasPrefix("-") ? p.del : .clear)
                }
            }
            .padding(.vertical, 8)
            .textSelection(.enabled)
        }
        .frame(maxHeight: 320)
    }
}

// MARK: - perguntas

struct AskCard: View {
    let it: ChatItem
    @ObservedObject var c: Conversation
    let p: Pal

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(it.isQuestion ? "?" : "!").font(.system(size: Z(15), weight: .heavy)).foregroundStyle(p.lacca)
                    .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 10).fill(p.laccaSoft))
                VStack(alignment: .leading, spacing: 1) {
                    Text(it.title ?? "Posso?").font(.system(size: Z(13), weight: .semibold)).foregroundStyle(p.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if let d = it.detail {
                        Text(d).font(.system(size: Z(11.5), design: .monospaced)).foregroundStyle(p.mute)
                            .lineLimit(4).textSelection(.enabled)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
            if let b = it.body, !b.isEmpty, it.answer == nil {
                CodeLines(text: b, p: p, diff: true).frame(maxHeight: 160)
                    .background(p.panel2).padding(.horizontal, 12).padding(.bottom, 8)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            Group {
                if let a = it.answer {
                    Text(a).font(.system(size: Z(11.5), weight: .semibold))
                        .foregroundStyle(a == "Não" || a == "Cancelado" || a == "Sem resposta" ? p.lacca : p.ok)
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(Capsule().fill(a == "Não" || a == "Cancelado" || a == "Sem resposta" ? p.laccaSoft : p.okSoft))
                } else {
                    FlowButtons(options: it.options ?? [], p: p) { c.answer(it.id, option: $0) }
                }
            }
            .padding(.leading, 54).padding(.trailing, 12).padding(.bottom, 12)
        }
        .frame(minWidth: 360, maxWidth: 620, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(RoundedRectangle(cornerRadius: 16).fill(p.panel))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(it.answer == nil ? p.lacca : p.line, lineWidth: it.answer == nil ? 1.5 : 1))
    }
}

struct FlowButtons: View {
    let options: [AskOption]
    let p: Pal
    let pick: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                Button { pick(o.label) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(o.label)
                        if let d = o.detail, !d.isEmpty { Text(d).font(.system(size: Z(11))).opacity(0.75).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .buttonStyle(Pill(p: p, primary: i == 0))
            }
        }
    }
}

// MARK: - campo de mensagem

struct Composer: View {
    @ObservedObject var c: Conversation
    @ObservedObject var ui: ChatUI
    let p: Pal
    @FocusState private var focused: Bool

    /// ⌘T / trocar de conversa: cursor já no campo, pronto pra digitar.
    static let focusNote = Notification.Name("dev.kevyn.dashi.focusComposer")
    func focusSoon() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true } }

    static let base = ["compact", "clear", "model", "cost", "context", "review", "init"]
    var suggestions: [String] {
        guard ui.draft.hasPrefix("/"), !ui.draft.contains(" ") else { return [] }
        let q = ui.draft.dropFirst().lowercased()
        let all = Array(NSOrderedSet(array: Self.base + c.commands)) as? [String] ?? Self.base
        return all.filter { q.isEmpty || $0.lowercased().hasPrefix(q) }.prefix(8).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(suggestions, id: \.self) { s in
                        Text("/" + s).font(.system(size: Z(12.5), design: .monospaced)).foregroundStyle(p.ink)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { ui.draft = "/" + s + " " }
                    }
                }
                .padding(6)
                .frame(width: 300)
                .background(RoundedRectangle(cornerRadius: 14).fill(p.panel))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.line, lineWidth: 1))
            }
            if let q = ui.quote {
                HStack(spacing: 8) {
                    Citacao(texto: q, p: p, nome: "Respondendo ao \(c.sushi.name)")
                    Button { withAnimation(.easeOut(duration: 0.15)) { ui.quote = nil } } label: {
                        Image(systemName: "xmark").font(.system(size: Z(10), weight: .bold)).foregroundStyle(p.mute)
                            .frame(width: 22, height: 22).background(Circle().fill(p.panel2))
                    }
                    .buttonStyle(.plain).help("Tirar citação")
                }
                .padding(.trailing, 50)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(alignment: .bottom, spacing: 8) {
                HStack(alignment: .bottom, spacing: 4) {
                    TextField("Mensagem pro \(c.sushi.name)", text: $ui.draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: Z(13.5)))
                        .foregroundStyle(p.ink)
                        .lineLimit(1...8)
                        .padding(.vertical, 9)
                        .focused($focused)
                        .onSubmit(send)
                        .onAppear(perform: focusSoon)
                        .onChange(of: c.id) { _, _ in focusSoon() }
                        .onReceive(NotificationCenter.default.publisher(for: Composer.focusNote)) { _ in focusSoon() }
                    Button {
                        let panel = NSOpenPanel()
                        panel.allowsMultipleSelection = true; panel.canChooseDirectories = true
                        panel.directoryURL = URL(fileURLWithPath: c.cwd)
                        if panel.runModal() == .OK {
                            let paths = panel.urls.map { $0.path.contains(" ") ? "\"\($0.path)\"" : $0.path }
                            ui.draft += (ui.draft.isEmpty || ui.draft.hasSuffix(" ") ? "" : " ") + paths.joined(separator: " ")
                        }
                    } label: {
                        Image(systemName: "paperclip").font(.system(size: Z(14))).foregroundStyle(p.mute).frame(width: 30, height: 32)
                    }
                    .buttonStyle(.plain).help("Anexar arquivo")
                }
                .padding(.leading, 14).padding(.trailing, 6)
                .background(RoundedRectangle(cornerRadius: 22).fill(p.panel))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(p.line, lineWidth: 1))

                if c.state == .working || c.state == .attention, ui.draft.isEmpty {
                    Button { c.interrupt() } label: {
                        Image(systemName: "stop.fill").font(.system(size: Z(13))).foregroundStyle(p.ink)
                            .frame(width: 42, height: 42).background(Circle().fill(p.panel2))
                    }
                    .buttonStyle(.plain).help("Parar")
                } else {
                    Button(action: send) {
                        Image(systemName: "arrow.up").font(.system(size: Z(16), weight: .bold)).foregroundStyle(.white)
                            .frame(width: 42, height: 42).background(Circle().fill(p.lacca))
                    }
                    .buttonStyle(.plain).keyboardShortcut(.return, modifiers: .command).help("Enviar")
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
    }

    func send() {
        let t = ui.draft
        guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        ui.draft = ""
        let q = ui.quote
        ui.quote = nil
        c.send(t, quote: q)
    }
}


// MARK: - passos (o que o Claude fez) fora do chat

/// No chat: uma pílula pequena por sequência de passos.
struct StepsPill: View {
    let tools: [ChatItem]
    @ObservedObject var ui: ChatUI
    let p: Pal

    var running: Bool { tools.contains { !$0.finished } }
    var errors: Int { tools.filter(\.isError).count }

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) {
                ui.showSteps = true
                ui.focusStep = tools.last?.id
            }
        } label: {
            HStack(spacing: 7) {
                if running { ProgressView().controlSize(.small).scaleEffect(0.55).frame(width: 12, height: 12) }
                else { Image(systemName: errors > 0 ? "exclamationmark.circle" : "checkmark.circle").font(.system(size: Z(11), weight: .semibold))
                        .foregroundStyle(errors > 0 ? p.lacca : p.ok) }
                Text(tools.count == 1 ? "1 passo" : "\(tools.count) passos").font(.system(size: Z(11.5), weight: .semibold)).foregroundStyle(p.ink)
                Text((running ? tools.last(where: { !$0.finished }) : tools.last)?.title ?? "")
                    .font(.system(size: Z(11.5))).foregroundStyle(p.mute).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: 300, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: Z(8), weight: .bold)).foregroundStyle(p.mute)
            }
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(Capsule().fill(p.panel2))
            .fixedSize()
        }
        .buttonStyle(.plain)
        .help("Ver no painel de passos")
    }
}

/// Painel da direita com todos os passos da conversa.
struct StepsPanel: View {
    @ObservedObject var c: Conversation
    @ObservedObject var ui: ChatUI
    let p: Pal

    var body: some View {
        let tools = c.items.filter { $0.kind == .tool }
        VStack(spacing: 0) {
            HStack {
                Text("Passos").font(.system(size: Z(13), weight: .bold)).foregroundStyle(p.ink)
                Text("\(tools.count)").font(.system(size: Z(11), weight: .semibold)).foregroundStyle(p.mute)
                    .padding(.horizontal, 7).padding(.vertical, 1).background(Capsule().fill(p.panel2))
                Spacer()
                Button { withAnimation(.easeOut(duration: 0.2)) { ui.showSteps = false } } label: {
                    Image(systemName: "xmark").font(.system(size: Z(10), weight: .bold)).foregroundStyle(p.mute)
                        .frame(width: 22, height: 22).background(Circle().fill(p.panel2))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(tools) { it in
                            StepRow(it: it, c: c, ui: ui, p: p, focused: ui.focusStep == it.id).id(it.id)
                        }
                        Color.clear.frame(height: 2).id("fimPassos")
                    }
                    .padding(.horizontal, 8).padding(.bottom, 10)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        MainActor.assumeIsolated { proxy.scrollTo(ui.focusStep ?? "fimPassos", anchor: ui.focusStep == nil ? .bottom : .center) }
                    }
                }
                .onChange(of: tools.count) { _, _ in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("fimPassos", anchor: .bottom) } }
                .onChange(of: ui.focusStep) { _, f in
                    guard let f else { return }
                    withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(f, anchor: .center) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        MainActor.assumeIsolated { if ui.focusStep == f { ui.focusStep = nil } }
                    }
                }
            }
        }
        .background(p.side)
    }
}

struct StepRow: View {
    let it: ChatItem
    let c: Conversation
    @ObservedObject var ui: ChatUI
    @ObservedObject var prof = Professor.shared
    let p: Pal
    let focused: Bool

    var hasBody: Bool { (it.body?.isEmpty == false) || (it.result?.isEmpty == false) }
    var isOpen: Bool { ui.open.contains(it.id) }

    var icon: String {
        switch it.toolName ?? "" {
        case "Bash": return "terminal"
        case "Read": return "doc.text"
        case "Edit", "MultiEdit": return "pencil"
        case "Write": return "doc.badge.plus"
        case "Grep", "Glob": return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        case "Task", "Agent": return "person.2"
        case "TodoWrite": return "checklist"
        default: return "wrench.and.screwdriver"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: icon).font(.system(size: Z(10.5))).foregroundStyle(p.mute)
                    .frame(width: 22, height: 22).background(RoundedRectangle(cornerRadius: 7).fill(p.panel2))
                VStack(alignment: .leading, spacing: 1) {
                    Text(it.title ?? "Ferramenta").font(.system(size: Z(12), weight: .semibold)).foregroundStyle(p.ink)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if let d = it.detail {
                        Text(d.oneLine).font(.system(size: Z(10.5), design: .monospaced)).foregroundStyle(p.mute)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer(minLength: 4)
                Group {
                    if !it.finished { ProgressView().controlSize(.small).scaleEffect(0.55) }
                    else if it.isError { Image(systemName: "xmark").foregroundStyle(p.lacca) }
                    else { Image(systemName: "checkmark").foregroundStyle(p.ok) }
                }
                .font(.system(size: Z(10), weight: .bold)).frame(width: 14, height: 22)
            }
            .padding(.horizontal, 8).padding(.vertical, 7)
            .contentShape(Rectangle())
            .onTapGesture {
                guard hasBody else { return }
                withAnimation(.easeOut(duration: 0.18)) {
                    if isOpen { ui.open.remove(it.id) } else { ui.open.insert(it.id) }
                }
            }
            if isOpen {
                VStack(alignment: .leading, spacing: 0) {
                    if let b = it.body, !b.isEmpty { CodeLines(text: b, p: p, diff: true) }
                    if let r = it.result, !r.isEmpty, !(it.toolName == "Edit" || it.toolName == "Write" || it.toolName == "TodoWrite") || it.isError {
                        CodeLines(text: String(r.prefix(3000)), p: p, diff: false).background(p.panel2)
                    }
                }
                .font(.system(size: Z(10.5)))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 6).padding(.bottom, 6)
            }
            if it.finished { porque }
        }
        .background(RoundedRectangle(cornerRadius: 11).fill(focused ? p.laccaSoft : (isOpen || it.explicacao != nil ? p.panel : .clear)))
        .animation(.easeOut(duration: 0.3), value: focused)
    }

    /// aprendizado: explica em 3 linhas o que esse passo faz
    @ViewBuilder var porque: some View {
        if let e = it.explicacao {
            VStack(alignment: .leading, spacing: 5) {
                Label("Por quê?", systemImage: "graduationcap").font(.system(size: Z(10.5), weight: .semibold)).foregroundStyle(p.lacca)
                Text(e).font(.system(size: Z(11.5))).foregroundStyle(p.ink).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(p.laccaSoft))
            .padding(.horizontal, 6).padding(.bottom, 6)
        } else if prof.pending.contains(it.id) {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small).scaleEffect(0.5).frame(width: 12, height: 12)
                Text("Explicando…").font(.system(size: Z(10.5))).foregroundStyle(p.mute)
            }
            .padding(.leading, 38).padding(.bottom, 6)
        } else if isOpen || prof.failed.contains(it.id) {
            Button { prof.explicar(it, in: c) } label: {
                Label(prof.failed.contains(it.id) ? "Não deu, tentar de novo" : "Por quê?", systemImage: "questionmark.circle")
                    .font(.system(size: Z(10.5), weight: .semibold))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(p.panel2))
                    .foregroundStyle(p.ink)
            }
            .buttonStyle(.plain)
            .padding(.leading, 38).padding(.bottom, 6)
        }
    }
}


// MARK: - mosaico (agentes lado a lado, estilo tiling)

struct MosaicView: View {
    @ObservedObject var store: ChatStore
    let p: Pal

    var body: some View {
        let list = store.mosaicList
        let agentMode = store.mosaicAgents && store.selected != nil
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if agentMode, let c = store.selected {
                    Text(c.title).font(.system(size: Z(13), weight: .bold)).foregroundStyle(p.ink).lineLimit(1)
                    let run = c.agents.filter { $0.status == .running }.count
                    Text(c.agents.isEmpty ? "nenhum agente ainda" : "\(c.agents.count) \(c.agents.count == 1 ? "agente" : "agentes")" + (run > 0 ? " · \(run) rodando" : ""))
                        .font(.system(size: Z(12))).foregroundStyle(p.mute).lineLimit(1)
                } else {
                    Text("Mosaico").font(.system(size: Z(13), weight: .bold)).foregroundStyle(p.ink)
                    Text(list.count == 1 ? "1 agente" : "\(list.count) agentes").font(.system(size: Z(12))).foregroundStyle(p.mute)
                }
                Spacer()
                MosaicModePill(store: store, p: p)
                Button { store.newConversation() } label: { Label("Nova", systemImage: "plus") }
                    .buttonStyle(Pill(p: p)).help("Nova conversa (⌘N)")
                Button { withAnimation(.easeInOut(duration: 0.3)) { store.mosaic = false } } label: {
                    Label("Sair", systemImage: "rectangle.split.2x1")
                }
                .buttonStyle(Pill(p: p, primary: true)).help("Voltar pra lista (⌘⇧M)")
            }
            .padding(.leading, 84).padding(.trailing, 12).frame(height: 40)
            if agentMode, let c = store.selected {
                AgentMosaic(c: c, p: p).id(c.id)
            } else {
            GeometryReader { geo in
                let n = max(list.count, 1)
                let cols = n <= 1 ? 1 : n == 3 ? 3 : n <= 4 ? 2 : 3
                let rows = Int(ceil(Double(n) / Double(cols)))
                let gap: CGFloat = 16
                let w = (geo.size.width - gap * CGFloat(cols + 1)) / CGFloat(cols)
                let h = (geo.size.height - gap * CGFloat(rows + 1)) / CGFloat(rows)
                VStack(spacing: gap) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: gap) {
                            ForEach(Array(list.enumerated())[(r * cols)..<min((r + 1) * cols, list.count)], id: \.element.id) { i, c in
                                MosaicTile(c: c, selected: store.selectedId == c.id, dark: p.dark,
                                           tint: tints[clientKey(c)], key: i < 9 ? i + 1 : nil)
                                    .frame(width: w, height: h)
                            }
                        }
                    }
                }
                .padding(gap)
                .animation(.easeInOut(duration: 0.3), value: list.map(\.id))
            }
            }
        }
        .background {
            // ⌘1…⌘9 pula pro quadro
            ForEach(Array((agentMode ? [] : list).prefix(9).enumerated()), id: \.element.id) { i, c in
                Button("") { store.select(c.id) }
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                    .opacity(0).allowsHitTesting(false)
            }
        }
    }

    /// "Acme Co · template" → "acme co"; sem cliente no título = a própria conversa
    func clientKey(_ c: Conversation) -> String {
        guard let r = c.title.range(of: " · ") else { return c.id }
        return c.title[..<r.lowerBound].lowercased().trimmingCharacters(in: .whitespaces)
    }

    /// mesmo cliente = mesma cor (a do primeiro quadro dele)
    var tints: [String: (UInt32, UInt32)] {
        var t: [String: (UInt32, UInt32)] = [:]
        for c in store.mosaicList where t[clientKey(c)] == nil { t[clientKey(c)] = c.sushi.tint }
        return t
    }
}

struct MosaicTile: View {
    @ObservedObject var c: Conversation
    let selected: Bool
    let dark: Bool
    /// cor do cliente (mesmo cliente = mesma cor)
    var tint: (UInt32, UInt32)? = nil
    var key: Int? = nil
    @StateObject private var ui: ChatUI = {
        let u = ChatUI(); u.persist = false; u.showSteps = false; return u
    }()

    var body: some View {
        let p = Pal(dark: dark, tint: tint ?? c.sushi.tint)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        // quem não está em foco fica apagadinho; quem precisa de você nunca apaga
        let dim = !selected && !ui.hover && c.state != .attention
        ChatPane(c: c, ui: ui, p: p, tile: true, key: key)
            .clipShape(shape)
            .overlay(shape.stroke(borderColor(p), lineWidth: selected ? 2.5 : 1.5))
            .overlay {
                if c.state == .attention { BordaTerminou(cor: p.amber, radius: 20) }
                else if c.state == .done && !selected { BordaTerminou(cor: p.ok, radius: 20) }
            }
            .shadow(color: .black.opacity(selected ? (dark ? 0.35 : 0.12) : 0), radius: 14, y: 6)
            .opacity(dim ? 0.62 : 1)
            .animation(.easeInOut(duration: 0.2), value: dim)
            .onHover { ui.hover = $0 }
            .simultaneousGesture(TapGesture().onEnded { ChatStore.shared.select(c.id) })
    }

    func borderColor(_ p: Pal) -> Color {
        switch c.state {
        case .attention: return p.amber
        case .done: return p.ok
        default: return p.lacca.opacity(selected ? 1 : 0.55)
        }
    }
}

/// terminou e você ainda não viu: a borda respira na cor do ingrediente (some quando você clica no quadro)
struct BordaTerminou: View {
    let cor: Color
    var radius: CGFloat = 16
    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .stroke(cor, lineWidth: 2.5)
            .phaseAnimator([false, true]) { v, aceso in
                v.opacity(aceso ? 1 : 0.35)
                    .shadow(color: cor.opacity(aceso ? 0.55 : 0), radius: aceso ? 10 : 2)
            } animation: { _ in .easeInOut(duration: 1.1) }
            .allowsHitTesting(false)
            .transition(.opacity)
    }
}
