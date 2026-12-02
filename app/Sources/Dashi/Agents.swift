import SwiftUI

// MARK: - subagentes (ferramenta Agent/Task) de uma conversa

struct AgentStep: Codable, Equatable, Identifiable {
    var id: String
    var title: String
}

enum AgentStatus: String, Codable { case running, done, failed, stopped }

struct SubAgent: Codable, Equatable, Identifiable {
    /// id do tool_use Agent/Task na conversa principal (= parent_tool_use_id das mensagens dele)
    var id: String
    var name: String
    var kind: String?
    var prompt: String?
    var taskId: String?
    var status: AgentStatus = .running
    var start = Date()
    var end: Date?
    var steps: [AgentStep] = []
    var lastText: String?
    var summary: String?
    var tokens = 0
    var toolUses = 0
    /// o usuário já clicou no quadro depois de terminar (para de pulsar)
    var seen = false

    init(id: String, name: String, kind: String?, prompt: String?) {
        self.id = id; self.name = name; self.kind = kind; self.prompt = prompt
    }

    mutating func finish(_ s: AgentStatus, summary text: String) {
        guard status == .running else { return }
        status = s
        end = Date()
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        summary = t.isEmpty ? lastText : String(t.prefix(6000))
    }

    var stepCount: Int { max(steps.count, toolUses) }

    var elapsed: String {
        let s = Int((end ?? Date()).timeIntervalSince(start))
        return s < 60 ? "\(s)s" : "\(s / 60)m\(String(format: "%02d", s % 60))"
    }
}

extension Conversation {
    func markAgentSeen(_ id: String) {
        guard let i = agents.firstIndex(where: { $0.id == id }), !agents[i].seen, agents[i].status != .running else { return }
        agents[i].seen = true
        ChatStore.shared.saveSoon()
    }
}

// MARK: - pílula Conversa / Agentes

struct MosaicModePill: View {
    @ObservedObject var store: ChatStore
    let p: Pal
    var body: some View {
        HStack(spacing: 0) {
            seg("Conversas", "square.grid.2x2", false)
            seg("Agentes", "person.2", true)
        }
        .padding(3)
        .background(Capsule().fill(p.panel2))
    }
    func seg(_ t: String, _ sym: String, _ v: Bool) -> some View {
        let on = store.mosaicAgents == v
        return Label(t, systemImage: sym)
            .font(.system(size: Z(12), weight: on ? .semibold : .regular))
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(on ? p.panel : .clear).shadow(color: .black.opacity(on ? 0.08 : 0), radius: 2, y: 1))
            .foregroundStyle(on ? p.ink : p.mute)
            .fixedSize()
            .contentShape(Capsule())
            .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { store.mosaicAgents = v } }
    }
}

// MARK: - mosaico de agentes: conversa grande à esquerda + lista compacta (uma linha por agente)

struct AgentMosaic: View {
    @ObservedObject var c: Conversation
    let p: Pal
    @StateObject private var ui = AgentListUI()

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 12
            let rightW = min(max(geo.size.width * 0.36, 300), 460)
            HStack(alignment: .top, spacing: gap) {
                MosaicTile(c: c, selected: true, dark: p.dark, tint: c.sushi.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                list.frame(width: rightW)
            }
            .padding(gap)
        }
    }

    var list: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Group {
            if c.agents.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "person.2.badge.plus").font(.system(size: Z(13))).foregroundStyle(p.mute)
                    Text("Quando o Claude chamar ajudantes, eles aparecem aqui")
                        .font(.system(size: Z(11.5))).foregroundStyle(p.mute).lineLimit(2)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(shape.strokeBorder(p.line, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(c.agents) { a in
                                AgentRow(c: c, a: a, p: p, open: ui.open.contains(a.id)) {
                                    c.markAgentSeen(a.id)
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        if ui.open.contains(a.id) { ui.open.remove(a.id) } else { ui.open.insert(a.id) }
                                    }
                                }
                                .id(a.id)
                            }
                        }
                        .padding(4)
                        .background(p.panel)
                        .clipShape(shape)
                        .overlay(shape.strokeBorder(p.line, lineWidth: 1))
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.never)
                    .onAppear { if let l = c.agents.last { proxy.scrollTo(l.id, anchor: .bottom) } }
                    .onChange(of: c.agents.count) { _, _ in
                        if let l = c.agents.last { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(l.id, anchor: .bottom) } }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Uma linha por agente: status, nome, o que está fazendo agora, tempo. Histórico fica atrás da seta.
struct AgentRow: View {
    @ObservedObject var c: Conversation
    let a: SubAgent
    let p: Pal
    let open: Bool
    let toggle: () -> Void
    @StateObject private var ui = AgentTileUI()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            line
            if open { history }
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(open ? p.panel2 : .clear))
        .overlay { if a.status == .done && !a.seen { BordaTerminou(cor: p.ok, radius: 12) } }
        .popover(isPresented: $ui.open, arrowEdge: .leading) { detailView }
    }

    var line: some View {
        HStack(spacing: 7) {
            statusMark.frame(width: 14, height: 14)
            Text(a.name).font(.system(size: Z(12), weight: .semibold)).foregroundStyle(p.ink)
                .lineLimit(1).layoutPriority(1)
            Text(now).font(.system(size: Z(11.5))).foregroundStyle(nowColor)
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            Group {
                if a.status == .running {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in Text(a.elapsed) }
                } else {
                    Text(a.elapsed)
                }
            }
            .font(.system(size: Z(10.5), weight: .medium, design: .monospaced)).monospacedDigit()
            .foregroundStyle(p.mute).fixedSize()
            Image(systemName: "chevron.right").font(.system(size: Z(8.5), weight: .bold)).foregroundStyle(p.mute)
                .rotationEffect(.degrees(open ? 90 : 0))
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .help(a.prompt?.oneLine ?? a.name)
    }

    @ViewBuilder var statusMark: some View {
        switch a.status {
        case .running: ProgressView().controlSize(.small).scaleEffect(0.5)
        case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: Z(11))).foregroundStyle(p.ok)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").font(.system(size: Z(10.5))).foregroundStyle(p.lacca)
        case .stopped: Image(systemName: "stop.circle").font(.system(size: Z(11))).foregroundStyle(p.mute)
        }
    }

    /// o que ele está fazendo agora (ou como terminou)
    var now: String {
        switch a.status {
        case .running: return a.steps.last.map { $0.title + "…" } ?? "começando…"
        case .done: return (a.summary ?? a.lastText)?.oneLine ?? "pronto"
        case .failed: return "falhou" + ((a.summary ?? "").isEmpty ? "" : " · " + a.summary!.oneLine)
        case .stopped: return "parou"
        }
    }
    var nowColor: Color {
        switch a.status {
        case .running: return p.mute
        case .done: return p.ok.opacity(0.9)
        case .failed: return p.lacca
        case .stopped: return p.mute
        }
    }

    var history: some View {
        let max = 12
        let all = Array(a.steps.enumerated())
        let shown = all.suffix(max)
        return VStack(alignment: .leading, spacing: 2) {
            if all.count > max {
                Text("+\(all.count - max) anteriores").font(.system(size: Z(10.5))).foregroundStyle(p.mute)
                    .padding(.leading, 21)
            }
            ForEach(shown, id: \.element.id) { i, s in
                let cur = a.status == .running && i == a.steps.count - 1
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(i + 1)").font(.system(size: Z(9.5), weight: .semibold, design: .monospaced))
                        .foregroundStyle(cur ? p.amber : p.mute).frame(width: 15, alignment: .trailing)
                    Text(s.title).font(.system(size: Z(11), weight: cur ? .semibold : .regular))
                        .foregroundStyle(cur ? p.ink : p.mute).lineLimit(1).truncationMode(.middle)
                }
            }
            if a.status != .running, let s = a.summary, !s.isEmpty {
                Text(s.oneLine).font(.system(size: Z(11))).lineLimit(3)
                    .foregroundStyle(a.status == .done ? p.ok : p.ink)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(a.status == .done ? p.okSoft : p.laccaSoft))
                    .padding(.top, 3)
            }
            HStack(spacing: 6) {
                Text(a.stepCount == 1 ? "1 passo" : "\(a.stepCount) passos")
                if a.tokens > 0 { Text("· \(a.tokens / 1000)k tokens") }
                Spacer(minLength: 0)
                Button { ui.open = true } label: {
                    Label("Ver tudo", systemImage: "arrow.up.left.and.arrow.down.right").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain).foregroundStyle(p.ink.opacity(0.75))
            }
            .font(.system(size: Z(10.5))).foregroundStyle(p.mute)
            .padding(.top, 3)
        }
        .padding(.leading, 9).padding(.trailing, 9).padding(.bottom, 7)
        .transition(.opacity)
    }

    var detailView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(a.name).font(.system(size: 14, weight: .bold))
                if let s = a.summary ?? a.lastText, !s.isEmpty {
                    Text(s).font(.system(size: 12.5)).textSelection(.enabled)
                } else {
                    Text("Ainda trabalhando…").foregroundStyle(.secondary)
                }
                if let pr = a.prompt, !pr.isEmpty {
                    Divider()
                    Text("Pedido").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    Text(pr).font(.system(size: 12)).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .padding(16)
        }
        .frame(width: 420, height: 360)
    }
}

@MainActor final class AgentTileUI: ObservableObject { @Published var open = false }
@MainActor final class AgentListUI: ObservableObject { @Published var open: Set<String> = [] }

// MARK: - lista de agentes na sidebar, embaixo da conversa

struct SidebarAgents: View {
    @ObservedObject var c: Conversation
    let p: Pal
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(c.agents.suffix(6)) { a in
                HStack(spacing: 7) {
                    Circle().fill(dot(a)).frame(width: 7, height: 7)
                        .phaseAnimator(a.status == .running ? [false, true] : [false]) { v, on in v.opacity(on ? 0.3 : 1) }
                            animation: { _ in .easeInOut(duration: 0.7) }
                    Text(a.name).font(.system(size: Z(11.5))).foregroundStyle(p.mute).lineLimit(1)
                }
            }
        }
        .padding(.leading, 10).padding(.vertical, 2)
        .overlay(alignment: .leading) { Rectangle().fill(p.line).frame(width: 2) }
        .padding(.leading, 66).padding(.trailing, 10).padding(.bottom, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            ChatStore.shared.select(c.id)
            withAnimation(.easeInOut(duration: 0.3)) { ChatStore.shared.mosaicAgents = true; ChatStore.shared.mosaic = true }
        }
        .help("Ver os agentes lado a lado")
    }
    func dot(_ a: SubAgent) -> Color {
        switch a.status {
        case .running: return p.amber
        case .done: return p.ok
        case .failed: return p.lacca
        case .stopped: return p.mute
        }
    }
}
