import AppKit
import SwiftUI

@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(activate: Bool = true) {
        if let w = window { w.makeKeyAndOrderFront(nil); NSApp.activate(); return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 640),
                         styleMask: [.titled, .closable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Ajustes"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.isOpaque = false
        w.backgroundColor = .clear
        let blur = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 600, height: 640))
        blur.material = .underWindowBackground
        blur.blendingMode = .behindWindow
        blur.state = .active
        let host = NSHostingView(rootView: SettingsView().environmentObject(Prefs.shared))
        host.translatesAutoresizingMaskIntoConstraints = false
        host.sizingOptions = []
        blur.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: blur.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: blur.trailingAnchor),
            host.topAnchor.constraint(equalTo: blur.topAnchor),
            host.bottomAnchor.constraint(equalTo: blur.bottomAnchor),
        ])
        w.contentView = blur
        w.setContentSize(NSSize(width: 600, height: 640))
        w.center()
        w.setFrameAutosaveName("DashiSettings")
        window = w
        if activate { w.makeKeyAndOrderFront(nil); NSApp.activate() } else { w.orderFront(nil) }
    }
}

@MainActor private final class PaneModel: ObservableObject { @Published var pane: Pane = .aparencia }

private enum Pane: String, CaseIterable, Identifiable {
    case aparencia = "Aparência", fonte = "Fonte", janela = "Janela", terminal = "Terminal"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .aparencia: "paintpalette"
        case .fonte: "textformat"
        case .janela: "macwindow"
        case .terminal: "terminal"
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var p: Prefs
    @StateObject private var nav = PaneModel()
    private var pane: Pane { nav.pane }

    var body: some View {
        VStack(spacing: 16) {
            Preview().environmentObject(p)
                .padding(.top, 34)
            GlassEffectContainer {
                HStack(spacing: 6) {
                    ForEach(Pane.allCases) { item in
                        Button { withAnimation(.snappy) { nav.pane = item } } label: {
                            Label(item.rawValue, systemImage: item.symbol)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(pane == item ? .regular.tint(.accentColor.opacity(0.35)).interactive()
                                                  : .regular.interactive(), in: .capsule)
                    }
                }
            }
            ScrollView {
                VStack(spacing: 12) {
                    switch pane {
                    case .aparencia: aparencia
                    case .fonte: fonte
                    case .janela: janela
                    case .terminal: terminal
                    }
                }
                .padding(.horizontal, 22).padding(.bottom, 22)
            }
            .scrollIndicators(.never)
        }
        .frame(minWidth: 560, minHeight: 600)
    }

    // MARK: panes

    private var aparencia: some View {
        VStack(spacing: 12) {
            Card("Tema") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(Themes.all) { t in ThemeChip(theme: t, selected: p.themeId == t.id) { p.themeId = t.id } }
                }
            }
            Card("Modo") {
                Picker("", selection: Binding(get: { p.mode }, set: { p.mode = $0; p.darkMode = nil })) {
                    ForEach(Mode.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                Text("O botão ☀︎/☾ na barra de título (⌘⇧D) alterna claro/escuro na hora. Escolher um modo aqui volta a seguir o tema.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var fonte: some View {
        VStack(spacing: 12) {
            Card("Fonte") {
                Picker("Família", selection: $p.fontFamily) {
                    ForEach(Prefs.fontChoices, id: \.self) { f in
                        Text(label(f)).tag(f)
                    }
                }
                Row("Tamanho", value: "\(Int(p.fontSize)) pt") {
                    Slider(value: $p.fontSize, in: 8...28, step: 1)
                }
                HStack(spacing: 8) {
                    ForEach(["SF Mono", "Departure Mono", "Monocraft"], id: \.self) { f in
                        Button(label(f)) { p.fontFamily = f }
                            .buttonStyle(.glass)
                            .tint(p.fontFamily == f ? .accentColor : nil)
                    }
                }
                Text("Fontes pixel ficam mais nítidas em 11, 22 (Departure) ou 12, 18 (Monocraft).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var janela: some View {
        VStack(spacing: 12) {
            Card("Fundo") {
                Picker("", selection: $p.backdrop) {
                    ForEach(Backdrop.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                Row("Opacidade", value: "\(Int(p.opacity * 100))%") {
                    Slider(value: $p.opacity, in: 0.3...1)
                }
            }
            Card("Forma") {
                Row("Arredondamento", value: p.cornerRadius == nil ? "padrão" : "\(Int(p.cornerRadius!)) pt") {
                    Slider(value: Binding(get: { p.cornerRadius ?? Double(Prefs.systemCornerRadius) },
                                          set: { p.cornerRadius = $0 }), in: 0...40, step: 1)
                }
                HStack {
                    Spacer()
                    Button("Usar padrão do macOS") { p.cornerRadius = nil }
                        .buttonStyle(.glass).controlSize(.small)
                        .disabled(p.cornerRadius == nil)
                }
                Row("Margem interna", value: "\(Int(p.padding)) pt") {
                    Slider(value: $p.padding, in: 0...28, step: 1)
                }
            }
        }
    }

    private func soundGrid(_ list: [(id: String, label: String)]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(list, id: \.id) { c in
                Button { p.finishSoundName = c.id; Sounds.play(c.id) } label: {
                    Text(c.label).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .tint(p.finishSoundName == c.id ? .accentColor : nil)
            }
        }
    }

    private var terminal: some View {
        VStack(spacing: 12) {
            Card("Cursor") {
                Picker("", selection: $p.cursor) {
                    ForEach(CursorShape.allCases) { Text($0.label).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                Toggle("Piscar", isOn: $p.cursorBlink)
            }
            Card("Claude") {
                Toggle("Sempre aceitar permissões", isOn: $p.skipPermissions)
                Text("Abre o Claude com --dangerously-skip-permissions. Vale para abas novas.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Conectar ao Chrome (Claude in Chrome)", isOn: $p.chrome)
                Text("Abre o Claude com --chrome, pra usar a extensão no Chrome. Vale para conversas novas.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Aviso na tela quando uma conversa terminar ou chamar você", isOn: $p.notifyBanner)
            }
            Card("Sons") {
                Toggle("Som ao enviar e receber mensagem", isOn: $p.messageSounds)
                    .onChange(of: p.messageSounds) { _, on in if on { Sounds.message("receber") } }
                Toggle("Tocar um som quando o Claude terminar", isOn: $p.finishSound)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fofos").font(.caption).foregroundStyle(.secondary)
                    soundGrid(Sounds.fofos)
                    Text("8-bit").font(.caption).foregroundStyle(.secondary)
                    soundGrid(Sounds.retro)
                }
                .disabled(!p.finishSound)
                Row("Volume", value: "\(Int(p.soundVolume * 100))%") {
                    Slider(value: $p.soundVolume, in: 0.1...1) { editing in if !editing { Sounds.play() } }
                }
                .disabled(!p.finishSound && !p.messageSounds)
            }
            Card("Teclado") {
                Toggle("Usar Option como Meta", isOn: $p.optionAsMeta)
            }
        }
    }

    private func label(_ f: String) -> String {
        switch f {
        case "SF Mono": "SF Mono (Terminal)"
        case "Departure Mono": "Departure Mono (pixel)"
        case "Monocraft": "Monocraft (Minecraft)"
        default: f
        }
    }
}

// MARK: pieces

private struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 13, weight: .semibold))
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }
}

private struct Row<Content: View>: View {
    let title: String, value: String
    @ViewBuilder let content: Content
    init(_ title: String, value: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.value = value; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value).monospacedDigit().foregroundStyle(.secondary)
            }
            content
        }
    }
}

private struct ThemeChip: View {
    let theme: Theme
    let selected: Bool
    let action: () -> Void
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let pal = theme.palette(dark: theme.fixedDark ?? (scheme == .dark))
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7).fill(Color(nsColor: pal.bg))
                    Text(">_").font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(nsColor: pal.cursor))
                }
                .frame(width: 34, height: 26)
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.15)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(theme.name).font(.system(size: 12, weight: .medium))
                    HStack(spacing: 3) {
                        ForEach([1, 2, 3, 4, 5, 6], id: \.self) { i in
                            Circle().fill(Color(nsColor: hex(pal.ansi[i]))).frame(width: 7, height: 7)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(selected ? .regular.tint(.accentColor.opacity(0.3)).interactive() : .regular.interactive(),
                     in: .rect(cornerRadius: 14))
    }
}

/// Live mini terminal with the chosen font, colors, opacity and corners.
private struct Preview: View {
    @EnvironmentObject var p: Prefs
    var body: some View {
        let pal = p.palette
        let font = Font(p.font(size: min(CGFloat(p.fontSize), 16)) as CTFont)
        let fg = Color(nsColor: pal.fg)
        func c(_ i: Int) -> Color { Color(nsColor: hex(pal.ansi[i])) }
        let radius = min(p.effectiveCorner, 40)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0.opacity(0.85)).frame(width: 9, height: 9) }
                Spacer()
                Spacer()
            }
            .padding(.bottom, 6)
            (Text("user@mac ").foregroundColor(c(2)) + Text("~ % ").foregroundColor(fg) + Text("claude").foregroundColor(fg))
            (Text("✻ ").foregroundColor(c(5)) + Text("Trabalhando… ").foregroundColor(c(3)) + Text("(12s · esc to interrupt)").foregroundColor(fg.opacity(0.55)))
            HStack(spacing: 0) {
                Text("❯ ").foregroundColor(c(4))
                cursorView(pal)
            }
        }
        .font(font)
        .padding(.horizontal, 14 + CGFloat(p.padding) / 2).padding(.vertical, 12)
        .frame(width: 420, alignment: .leading)
        .background {
            ZStack {
                if p.backdrop == .glass {
                    Color.clear.glassEffect(.clear, in: .rect(cornerRadius: radius))
                } else if p.backdrop == .frosted {
                    RoundedRectangle(cornerRadius: radius).fill(.ultraThinMaterial)
                }
                RoundedRectangle(cornerRadius: radius)
                    .fill(Color(nsColor: pal.bg).opacity(p.backdrop == .solid ? p.opacity : min(p.opacity, 0.92)))
            }
        }
        .clipShape(.rect(cornerRadius: radius))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
        .animation(.snappy, value: p.cornerRadius)
    }

    @ViewBuilder private func cursorView(_ pal: Palette) -> some View {
        let col = Color(nsColor: pal.cursor)
        switch p.cursor {
        case .block: Rectangle().fill(col).frame(width: 8, height: 15)
        case .bar: Rectangle().fill(col).frame(width: 2, height: 15)
        case .underline: Rectangle().fill(col).frame(width: 8, height: 2).frame(height: 15, alignment: .bottom)
        }
    }
}
