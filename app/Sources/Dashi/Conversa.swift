import SwiftUI

// Conversa com cara de WhatsApp (tudo ligado):
// balões por parágrafo, grupos com cauda, hora no fim do grupo, separador de dia fixo,
// passos como linha de sistema, cartões de arquivo/link, citar, reação, digitando/lido,
// fila, respostas rápidas, texto longo recolhido e papel de parede com o mascote.

private let horaFmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR"); f.dateFormat = "HH:mm"; return f }()

/// abraça o conteúdo, mas nunca passa de `max` (frame(maxWidth:) esticaria tudo)
struct Capped: Layout {
    var max: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let v = subviews.first else { return .zero }
        let w = min(proposal.width ?? max, max)
        return v.sizeThatFits(ProposedViewSize(width: w, height: nil))
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: b.height))
    }
}

// MARK: - montagem das linhas

enum CBit: Identifiable {
    case text(id: String, item: ChatItem, part: Int, text: String, code: Bool)
    case ask(ChatItem)
    case file(id: String, tool: ChatItem, add: Int, del: Int)
    case link(id: String, url: URL)

    var id: String {
        switch self {
        case .text(let id, _, _, _, _), .file(let id, _, _, _), .link(let id, _): return id
        case .ask(let it): return it.id
        }
    }
    var isBubble: Bool {
        switch self { case .text, .ask: return true; default: return false }
    }
}

enum CRow: Identifiable {
    case user([ChatItem])
    case claude([CBit])
    case steps([ChatItem])
    case note(ChatItem)
    var id: String {
        switch self {
        case .user(let g): return "u" + (g.first?.id ?? "")
        case .claude(let g): return "c" + (g.first?.id ?? "")
        case .steps(let g): return "s" + (g.first?.id ?? "")
        case .note(let it): return it.id
        }
    }
}

struct DaySection: Identifiable {
    var id: String
    var date: Date
    var rows: [CRow]
}

enum Conversa {
    static func build(_ items: [ChatItem]) -> [DaySection] {
        let cal = Calendar.current
        var days: [DaySection] = []
        var rows: [CRow] = []
        var users: [ChatItem] = []
        var bits: [CBit] = []
        var tools: [ChatItem] = []
        var files: [CBit] = []
        var day: Date?

        func flushUsers() { if !users.isEmpty { rows.append(.user(users)); users = [] } }
        func flushClaude() {
            // cartões de arquivo vão antes da pergunta final (a pergunta fica por último, com a cauda)
            var asks: [CBit] = []
            while let l = bits.last, case .ask = l { asks.insert(bits.removeLast(), at: 0) }
            bits += files + asks; files = []
            if !bits.isEmpty { rows.append(.claude(bits)); bits = [] }
        }
        func flushTools() {
            guard !tools.isEmpty else { return }
            flushClaude()
            rows.append(.steps(tools))
            files = fileBits(tools)
            tools = []
        }
        func flushAll() { flushTools(); flushUsers(); flushClaude() }
        func closeDay() {
            flushAll()
            if let d = day, !rows.isEmpty { days.append(DaySection(id: "d\(Int(d.timeIntervalSince1970))", date: d, rows: rows)) }
            rows = []
        }

        for it in items {
            if it.kind == .text && it.text.isEmpty && !it.live { continue }
            let d = cal.startOfDay(for: it.date)
            if day != d { closeDay(); day = d }
            switch it.kind {
            case .user:
                flushTools(); flushClaude()
                users.append(it)
            case .note:
                flushAll()
                rows.append(.note(it))
            case .tool:
                flushUsers()
                tools.append(it)
            case .text:
                flushTools(); flushUsers()
                let parts = paragraphs(it.text)
                for (i, p) in parts.enumerated() {
                    bits.append(.text(id: "\(it.id)#\(i)", item: it, part: i, text: p.text, code: p.code))
                }
                if !it.live {
                    for (i, u) in links(it.text).enumerated() { bits.append(.link(id: "\(it.id)@\(i)", url: u)) }
                }
            case .ask:
                flushTools(); flushUsers()
                bits.append(.ask(it))
            }
        }
        closeDay()
        return days
    }

    /// cada parágrafo vira um balão; bloco de código vira balão próprio
    static func paragraphs(_ s: String) -> [(code: Bool, text: String)] {
        var out: [(Bool, String)] = []
        for part in ClaudeBubble.split(s) {
            if part.code { out.append((true, part.text)); continue }
            let ps = part.text.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if ps.isEmpty { out.append((false, part.text)) } else { out += ps.map { (false, $0) } }
        }
        return out.isEmpty ? [(false, " ")] : out
    }

    static func links(_ s: String) -> [URL] {
        guard let det = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        var seen = Set<String>(), out: [URL] = []
        for m in det.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
            guard let u = m.url, ["http", "https"].contains(u.scheme ?? ""), seen.insert(u.absoluteString).inserted else { continue }
            out.append(u)
            if out.count == 2 { break }
        }
        return out
    }

    /// arquivos editados/criados nesses passos (um cartão por arquivo)
    static func fileBits(_ tools: [ChatItem]) -> [CBit] {
        var order: [String] = []
        var acc: [String: (ChatItem, Int, Int)] = [:]
        for t in tools where ["Edit", "MultiEdit", "Write"].contains(t.toolName ?? "") && t.finished && !t.isError {
            guard let path = t.detail else { continue }
            let (a, d) = diffCount(t.body ?? "", write: t.toolName == "Write")
            if let old = acc[path] { acc[path] = (t, old.1 + a, old.2 + d) }
            else { order.append(path); acc[path] = (t, a, d) }
        }
        return order.prefix(4).compactMap { p in acc[p].map { .file(id: "f" + $0.0.id, tool: $0.0, add: $0.1, del: $0.2) } }
    }

    static func diffCount(_ body: String, write: Bool) -> (Int, Int) {
        let lines = body.components(separatedBy: "\n")
        if write { return (lines.filter { $0.hasPrefix("+") }.count, 0) }
        let olds = lines.filter { $0.hasPrefix("-") }.map { String($0.dropFirst()) }
        let news = lines.filter { $0.hasPrefix("+") }.map { String($0.dropFirst()) }
        let so = Set(olds), sn = Set(news)
        return (news.filter { !so.contains($0) }.count, olds.filter { !sn.contains($0) }.count)
    }

    static func dayLabel(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Hoje" }
        if cal.isDateInYesterday(d) { return "Ontem" }
        let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = cal.isDate(d, equalTo: Date(), toGranularity: .year) ? "EEEE, d 'de' MMMM" : "d 'de' MMMM 'de' yyyy"
        let s = f.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// "leu 2 arquivos e editou timer.tpl"
    static func resumo(_ tools: [ChatItem]) -> String {
        func n(_ names: Set<String>) -> [ChatItem] { tools.filter { names.contains($0.toolName ?? "") } }
        func arq(_ t: [ChatItem], _ verbo: String) -> String? {
            let nomes = Array(NSOrderedSet(array: t.compactMap { ($0.detail as NSString?)?.lastPathComponent })) as? [String] ?? []
            if nomes.isEmpty { return nil }
            if nomes.count <= 2 { return verbo + " " + nomes.joined(separator: " e ") }
            return "\(verbo) \(nomes.count) arquivos"
        }
        var out: [String] = []
        let lidos = n(["Read"]).count
        if lidos > 0 { out.append(lidos == 1 ? "leu 1 arquivo" : "leu \(lidos) arquivos") }
        let busca = n(["Grep", "Glob"]).count
        if busca > 0 { out.append(busca == 1 ? "procurou 1 vez" : "procurou \(busca) vezes") }
        if let e = arq(n(["Edit", "MultiEdit"]), "editou") { out.append(e) }
        if let w = arq(n(["Write"]), "criou") { out.append(w) }
        let cmd = n(["Bash"]).count
        if cmd > 0 { out.append(cmd == 1 ? "rodou 1 comando" : "rodou \(cmd) comandos") }
        let web = n(["WebFetch", "WebSearch"]).count
        if web > 0 { out.append(web == 1 ? "olhou 1 página" : "olhou \(web) páginas") }
        let ag = n(["Agent", "Task"]).count
        if ag > 0 { out.append(ag == 1 ? "chamou 1 ajudante" : "chamou \(ag) ajudantes") }
        let outros = tools.count - lidos - busca - cmd - web - ag - n(["Edit", "MultiEdit", "Write"]).count
        if outros > 0 { out.append(outros == 1 ? "usou 1 ferramenta" : "usou \(outros) ferramentas") }
        guard !out.isEmpty else { return "trabalhou" }
        if out.count == 1 { return out[0] }
        return out.dropLast().joined(separator: ", ") + " e " + out.last!
    }
}

// MARK: - forma do balão (cantos agrupados + cauda)

struct BubbleShape: Shape {
    var eu: Bool
    var first: Bool
    var last: Bool

    func path(in r: CGRect) -> Path {
        let big: CGFloat = 18, small: CGFloat = 6
        let topIn = first ? big : small
        let botIn = last ? 4 : small
        var p = UnevenRoundedRectangle(
            topLeadingRadius: eu ? big : topIn, bottomLeadingRadius: eu ? big : botIn,
            bottomTrailingRadius: eu ? botIn : big, topTrailingRadius: eu ? topIn : big,
            style: .continuous).path(in: r)
        guard last else { return p }
        var t = Path()
        let y = r.maxY
        if eu {
            let x = r.maxX - 6
            t.move(to: CGPoint(x: x, y: y - 14))
            t.addCurve(to: CGPoint(x: x + 12, y: y), control1: CGPoint(x: x, y: y - 6), control2: CGPoint(x: x + 4, y: y - 2))
            t.addLine(to: CGPoint(x: x, y: y))
        } else {
            let x = r.minX + 6
            t.move(to: CGPoint(x: x, y: y - 14))
            t.addCurve(to: CGPoint(x: x - 12, y: y), control1: CGPoint(x: x, y: y - 6), control2: CGPoint(x: x - 4, y: y - 2))
            t.addLine(to: CGPoint(x: x, y: y))
        }
        t.closeSubpath()
        p = p.union(t)
        return p
    }
}

// MARK: - separador de dia e linha de passos

struct DiaPill: View {
    let date: Date
    let p: Pal
    var body: some View {
        Text(Conversa.dayLabel(date))
            .font(.system(size: Z(11.5), weight: .semibold)).foregroundStyle(p.mute)
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(Capsule().fill(p.panel2))
            .overlay(Capsule().stroke(p.line, lineWidth: 1))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }
}

struct StepsLine: View {
    let tools: [ChatItem]
    @ObservedObject var ui: ChatUI
    let p: Pal

    var running: Bool { tools.contains { !$0.finished } }
    var errors: Int { tools.filter(\.isError).count }

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { ui.showSteps = true; ui.focusStep = tools.last?.id }
        } label: {
            HStack(spacing: 6) {
                if running {
                    ProgressView().controlSize(.small).scaleEffect(0.5).frame(width: 10, height: 10)
                    Text(tools.last(where: { !$0.finished })?.title ?? "trabalhando").lineLimit(1)
                } else {
                    Circle().fill(errors > 0 ? p.lacca : p.ok).frame(width: 5, height: 5)
                    Text(Conversa.resumo(tools)).lineLimit(1).truncationMode(.middle)
                }
                Text("·")
                Text(tools.count == 1 ? "ver passo" : "ver \(tools.count) passos")
                    .fontWeight(.semibold).foregroundStyle(p.lacca)
            }
            .font(.system(size: Z(11.5))).foregroundStyle(p.mute)
            .frame(maxWidth: 520)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .help("Ver no painel de passos")
    }
}

// MARK: - balões

struct UserGroup: View {
    let items: [ChatItem]
    /// o Claude já pegou (tem coisa dele depois)
    let read: Bool
    let p: Pal

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                let last = i == items.count - 1
                let fila = it.queued == true && !read
                VStack(alignment: .trailing, spacing: 2) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let q = it.quote { Citacao(texto: q, p: p, euLado: true) }
                        InlineHora(md: AttributedString(it.text), hora: last || fila ? horaFmt.string(from: it.date) : nil,
                                   check: fila ? .fila : (read ? .lido : .enviado), cor: .white, size: Z(13.5))
                    }
                    .padding(.horizontal, 12).padding(.top, 7).padding(.bottom, 6)
                    .modifier(Cap(max: 520))
                    .background(BubbleShape(eu: true, first: i == 0, last: last).fill(p.euBubble))
                    .foregroundStyle(.white)
                    .opacity(fila ? 0.62 : 1)
                    if fila {
                        Text("na fila, ele lê no próximo passo").font(.system(size: Z(11))).foregroundStyle(p.mute)
                            .padding(.trailing, 4)
                    }
                }
            }
        }
    }
}

enum CheckKind { case nada, enviado, lido, fila }

/// texto com a hora na mesma linha (no cantinho de baixo, igual WhatsApp)
struct InlineHora: View {
    let md: AttributedString
    let hora: String?
    var check: CheckKind = .nada
    let cor: Color
    let size: CGFloat
    var mute: Color? = nil

    var body: some View {
        if let hora {
            let reserva = String(repeating: "\u{2007}", count: check == .nada ? 7 : 11)
            (Text(md) + Text(reserva).font(.system(size: size * 0.8)))
                .font(.system(size: size)).foregroundStyle(cor)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .overlay(alignment: .bottomTrailing) { carimbo(hora).offset(y: 2) }
        } else {
            Text(md).font(.system(size: size)).foregroundStyle(cor)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }

    func carimbo(_ h: String) -> some View {
        HStack(spacing: 3) {
            Text(h)
            switch check {
            case .nada: EmptyView()
            case .enviado: Text("✓✓")
            case .lido: Text("✓✓").foregroundStyle(Color(red: 0.62, green: 0.88, blue: 1.0)).opacity(1 / 0.7)
            case .fila: Image(systemName: "clock").font(.system(size: Z(9)))
            }
        }
        .font(.system(size: Z(10.5)))
        .foregroundStyle(mute ?? cor)
        .opacity(mute == nil ? 0.7 : 1)
        .allowsHitTesting(false)
    }
}

struct Citacao: View {
    let texto: String
    let p: Pal
    var euLado = false
    var nome = "Claude"
    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(euLado ? Color.white.opacity(0.75) : p.lacca).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(nome).font(.system(size: Z(11), weight: .semibold)).opacity(0.9)
                Text(texto.oneLine).font(.system(size: Z(12))).opacity(0.85).lineLimit(2)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
        }
        .background(euLado ? Color.white.opacity(0.14) : p.panel2)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct ClaudeGroup: View {
    let bits: [CBit]
    @ObservedObject var c: Conversation
    @ObservedObject var ui: ChatUI
    let p: Pal

    var bubbles: [CBit] { bits.filter(\.isBubble) }

    var body: some View {
        let bs = bubbles
        HStack(alignment: .bottom, spacing: 8) {
            Circle().fill(p.panel2).frame(width: 28, height: 28)
                .overlay(SushiView(sushi: c.sushi).frame(width: 17, height: 16))
            VStack(alignment: .leading, spacing: 2) {
                ForEach(bits) { b in
                    let i = bs.firstIndex { $0.id == b.id }
                    view(b, first: i == 0, last: i == bs.count - 1 && b.id == bits.last?.id)
                }
            }
            Spacer(minLength: 80)
        }
    }

    @ViewBuilder func view(_ b: CBit, first: Bool, last: Bool) -> some View {
        switch b {
        case .text(let id, let it, let part, let text, let code):
            TextBubble(key: id, it: it, part: part, text: text, code: code, first: first, last: last, c: c, ui: ui, p: p)
        case .ask(let it):
            AskBubble(it: it, first: first, last: last, c: c, p: p)
        case .file(_, let tool, let add, let del):
            FileCard(tool: tool, add: add, del: del, ui: ui, p: p).padding(.top, 2)
        case .link(_, let url):
            LinkCard(url: url, p: p).padding(.top, 2)
        }
    }
}

struct TextBubble: View {
    let key: String
    let it: ChatItem
    let part: Int
    let text: String
    let code: Bool
    let first: Bool
    let last: Bool
    @ObservedObject var c: Conversation
    @ObservedObject var ui: ChatUI
    let p: Pal

    var longo: Bool { !code && (text.count > 650 || text.components(separatedBy: "\n").count > 9) }
    var aberto: Bool { ui.open.contains("mais" + key) }
    var heart: Bool { it.hearts?.contains(part) == true }
    var hora: String? { last && !it.live ? horaFmt.string(from: it.date) : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if code {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(text).font(.system(size: Z(12), design: .monospaced)).foregroundStyle(p.ink)
                        .textSelection(.enabled).padding(10)
                }
                .background(RoundedRectangle(cornerRadius: 10).fill(p.panel2))
                if let hora { Text(hora).font(.system(size: Z(10.5))).foregroundStyle(p.mute).frame(maxWidth: .infinity, alignment: .trailing) }
            } else if longo && !aberto {
                Text(ClaudeBubble.md(text)).font(.system(size: Z(13.5))).foregroundStyle(p.ink)
                    .lineLimit(6).fixedSize(horizontal: false, vertical: true)
                maisBotao("ler mais")
            } else {
                InlineHora(md: ClaudeBubble.md(text), hora: hora, cor: p.ink, size: Z(13.5), mute: p.mute)
                if longo { maisBotao("ler menos") }
            }
        }
        .padding(.horizontal, 12).padding(.top, 7).padding(.bottom, 6)
        .modifier(Cap(max: 620))
        .background(BubbleShape(eu: false, first: first, last: last).fill(p.panel))
        .overlay(BubbleShape(eu: false, first: first, last: last).stroke(p.line, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if ui.hoverBubble == key && !it.live {
                Button { ui.quote = text; NotificationCenter.default.post(name: Composer.focusNote, object: nil) } label: {
                    Image(systemName: "arrowshape.turn.up.left.fill").font(.system(size: Z(10)))
                        .foregroundStyle(p.mute).frame(width: 24, height: 24)
                        .background(Circle().fill(p.panel2)).overlay(Circle().stroke(p.line, lineWidth: 1))
                }
                .buttonStyle(.plain).help("Responder citando").offset(x: 30, y: 0)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if heart {
                Text("♥").font(.system(size: Z(11), weight: .bold)).foregroundStyle(p.lacca)
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(Capsule().fill(p.panel).shadow(color: .black.opacity(0.08), radius: 3, y: 1))
                    .overlay(Capsule().stroke(p.line, lineWidth: 1))
                    .offset(x: 8, y: 11)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.bottom, heart ? 10 : 0)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { if h { ui.hoverBubble = key } else if ui.hoverBubble == key { ui.hoverBubble = nil } } }
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { c.toggleHeart(it.id, part: part) }
        })
    }

    func maisBotao(_ t: String) -> some View {
        Button(t) {
            withAnimation(.easeOut(duration: 0.2)) {
                if aberto { ui.open.remove("mais" + key) } else { ui.open.insert("mais" + key) }
            }
        }
        .buttonStyle(.plain).font(.system(size: Z(12.5), weight: .semibold)).foregroundStyle(p.lacca)
    }
}

/// pergunta do Claude: vira balão; as opções aparecem como respostas rápidas em cima do campo
struct AskBubble: View {
    let it: ChatItem
    let first: Bool
    let last: Bool
    @ObservedObject var c: Conversation
    let p: Pal

    var negou: Bool { ["Não", "Cancelado", "Sem resposta"].contains(it.answer ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(it.title ?? "Posso?").font(.system(size: Z(13.5), weight: it.isQuestion ? .regular : .semibold))
                .foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
            if !it.isQuestion, let d = it.detail {
                Text(d).font(.system(size: Z(11.5), design: .monospaced)).foregroundStyle(p.mute)
                    .lineLimit(4).textSelection(.enabled)
            }
            if let b = it.body, !b.isEmpty, it.answer == nil, !it.isQuestion {
                CodeLines(text: b, p: p, diff: true).frame(maxHeight: 160)
                    .background(p.panel2).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            if let a = it.answer {
                Text(a).font(.system(size: Z(11.5), weight: .semibold))
                    .foregroundStyle(negou ? p.lacca : p.ok)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Capsule().fill(negou ? p.laccaSoft : p.okSoft))
            }
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 8)
        .modifier(Cap(max: 620))
        .background(BubbleShape(eu: false, first: first, last: last).fill(p.panel))
        .overlay(BubbleShape(eu: false, first: first, last: last)
            .stroke(it.answer == nil ? p.lacca : p.line, lineWidth: it.answer == nil ? 1.5 : 1))
    }
}

// MARK: - cartões

struct FileCard: View {
    let tool: ChatItem
    let add: Int
    let del: Int
    @ObservedObject var ui: ChatUI
    let p: Pal

    var nome: String { ((tool.detail ?? "") as NSString).lastPathComponent }
    var ext: String { let e = (nome as NSString).pathExtension; return e.isEmpty ? "txt" : String(e.prefix(4)) }

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { ui.showSteps = true; ui.focusStep = tool.id }
        } label: {
            HStack(spacing: 10) {
                Text(ext).font(.system(size: Z(10), weight: .semibold, design: .monospaced)).foregroundStyle(p.mute)
                    .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10).fill(p.panel2))
                VStack(alignment: .leading, spacing: 1) {
                    Text(nome).font(.system(size: Z(12.5), weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    Text(tool.toolName == "Write" ? "criado" : "editado").font(.system(size: Z(11.5))).foregroundStyle(p.mute)
                }
                Spacer(minLength: 10)
                HStack(spacing: 4) {
                    if add > 0 { Text("+\(add)").foregroundStyle(p.ok) }
                    if del > 0 { Text("−\(del)").foregroundStyle(p.lacca) }
                }
                .font(.system(size: Z(11), design: .monospaced))
            }
            .padding(.leading, 8).padding(.trailing, 12).padding(.vertical, 8)
            .frame(width: 300)
            .background(RoundedRectangle(cornerRadius: 14).fill(p.panel))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.line, lineWidth: 1))
        }
        .buttonStyle(.plain).help(tool.detail ?? "")
    }
}

struct LinkCard: View {
    let url: URL
    let p: Pal

    var preview: String? {
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return q.first { ["theme_installation_id", "preview_theme_id"].contains($0.name) }?.value
    }
    var host: String { (url.host ?? url.absoluteString).replacingOccurrences(of: "www.", with: "") }
    var titulo: String {
        if let id = preview { return "Prévia #\(id)" }
        let path = url.path.split(separator: "/").last.map(String.init) ?? ""
        return path.isEmpty ? host : path.replacingOccurrences(of: "-", with: " ")
    }

    var body: some View {
        Button { abrir() } label: {
            HStack(spacing: 10) {
                Image(systemName: preview != nil ? "eye" : "globe").font(.system(size: Z(13)))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10).fill(p.lacca))
                VStack(alignment: .leading, spacing: 1) {
                    Text(titulo).font(.system(size: Z(12.5), weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    Text(host + " · abrir no Firefox").font(.system(size: Z(11.5))).foregroundStyle(p.mute).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.right").font(.system(size: Z(10), weight: .bold)).foregroundStyle(p.mute)
            }
            .padding(.leading, 8).padding(.trailing, 12).padding(.vertical, 8)
            .frame(width: 300)
            .background(RoundedRectangle(cornerRadius: 14).fill(p.panel))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.line, lineWidth: 1))
        }
        .buttonStyle(.plain).help(url.absoluteString)
    }

    func abrir() {
        let ff = URL(fileURLWithPath: "/Applications/Firefox Developer Edition.app")
        if FileManager.default.fileExists(atPath: ff.path) {
            NSWorkspace.shared.open([url], withApplicationAt: ff, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - digitando (três pontinhos)

struct DotsBubble: View {
    @ObservedObject var c: Conversation
    let p: Pal
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Circle().fill(p.panel2).frame(width: 28, height: 28)
                .overlay(SushiView(sushi: c.sushi, animating: true).frame(width: 17, height: 16))
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(spacing: 4) {
                    ForEach(0..<3) { i in
                        let ph = sin((t * 2 * .pi / 1.2) - Double(i) * 0.7)
                        Circle().fill(p.mute).frame(width: 6, height: 6)
                            .opacity(0.35 + max(0, ph) * 0.65).offset(y: -max(0, ph) * 3)
                    }
                }
            }
            .frame(height: 14)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(BubbleShape(eu: false, first: true, last: true).fill(p.panel))
            .overlay(BubbleShape(eu: false, first: true, last: true).stroke(p.line, lineWidth: 1))
            Spacer()
        }
        .padding(.top, 8)
    }
}

// MARK: - respostas rápidas (em cima do campo)

struct QuickReplies: View {
    let ask: ChatItem
    @ObservedObject var c: Conversation
    let p: Pal

    var body: some View {
        FlowRight(spacing: 6) {
            ForEach(Array((ask.options ?? []).enumerated()), id: \.offset) { i, o in
                Button { c.answer(ask.id, option: o.label) } label: {
                    Text(o.label).font(.system(size: Z(12.5), weight: .semibold))
                        .padding(.horizontal, 13).padding(.vertical, 6)
                        .background(Capsule().fill(i == 0 ? p.lacca : p.win))
                        .overlay(Capsule().stroke(p.lacca, lineWidth: 1.5))
                        .foregroundStyle(i == 0 ? Color.white : p.lacca)
                }
                .buttonStyle(.plain)
                .help(o.detail ?? "")
            }
        }
        .padding(.horizontal, 18).padding(.top, 4)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// quebra linha e encosta à direita
struct FlowRight: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 600
        let lines = rows(w, subviews)
        let h = lines.map(\.h).reduce(0, +) + spacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: w, height: h)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = b.minY
        for l in rows(b.width, subviews) {
            var x = b.maxX - l.w
            for i in l.idx {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += l.h + spacing
        }
    }
    private func rows(_ w: CGFloat, _ sv: Subviews) -> [(idx: [Int], w: CGFloat, h: CGFloat)] {
        var out: [(idx: [Int], w: CGFloat, h: CGFloat)] = []
        var cur: [Int] = [], cw: CGFloat = 0, ch: CGFloat = 0
        for i in sv.indices {
            let s = sv[i].sizeThatFits(.unspecified)
            if !cur.isEmpty && cw + spacing + s.width > w { out.append((cur, cw, ch)); cur = []; cw = 0; ch = 0 }
            cw += (cur.isEmpty ? 0 : spacing) + s.width; ch = max(ch, s.height); cur.append(i)
        }
        if !cur.isEmpty { out.append((cur, cw, ch)) }
        return out
    }
}

// MARK: - papel de parede: o mascote da conversa, descolorido (vibe Nintendo)

struct MascotWallpaper: View, Equatable {
    let sushiId: String
    let dark: Bool

    static func == (a: Self, b: Self) -> Bool { a.sushiId == b.sushiId && a.dark == b.dark }

    var body: some View {
        let sprite = Self.sprite(Sushi.byId(sushiId), dark: dark)
        Canvas(rendersAsynchronously: true) { g, size in
            let px: CGFloat = 2.2
            let stepX: CGFloat = 74, stepY: CGFloat = 64
            var row = 0
            var y: CGFloat = 14
            while y < size.height + stepY {
                var x: CGFloat = (row % 2 == 0 ? 12 : 12 + stepX / 2)
                while x < size.width + stepX {
                    g.drawLayer { l in
                        l.translateBy(x: x, y: y)
                        l.scaleBy(x: px, y: px)
                        for (cor, path) in sprite { l.fill(path, with: .color(cor)) }
                    }
                    x += stepX
                }
                y += stepY; row += 1
            }
        }
        .opacity(dark ? 0.07 : 0.09)
        .allowsHitTesting(false)
    }

    /// um Path por tom de cinza (pixels juntos), em unidades de pixel
    static func sprite(_ s: Sushi, dark: Bool) -> [(Color, Path)] {
        var byTone: [Int: Path] = [:]
        for (r, row) in s.rows.enumerated() {
            for (c, ch) in row.enumerated() {
                guard let v = Sushi.hexes[ch] else { continue }
                let rr = Double((v >> 16) & 0xff), gg = Double((v >> 8) & 0xff), bb = Double(v & 0xff)
                // cinza em 4 tons: escuro = contorno, claro = arroz
                let lum = (0.299 * rr + 0.587 * gg + 0.114 * bb) / 255
                let tone = min(3, Int(lum * 4))
                byTone[tone, default: Path()].addRect(CGRect(x: c, y: r, width: 1, height: 1).insetBy(dx: -0.04, dy: -0.04))
            }
        }
        let ramp: [Double] = dark ? [0.95, 0.7, 0.45, 0.25] : [0.12, 0.38, 0.62, 0.86]
        return byTone.sorted { $0.key < $1.key }.map { (Color(white: ramp[$0.key]), $0.value) }
    }
}

struct Cap: ViewModifier {
    let max: CGFloat
    func body(content: Content) -> some View { Capped(max: max) { content } }
}
