import SwiftUI

@MainActor
final class TrilhaUI: ObservableObject {
    @Published var open: Set<String> = []
}

/// Aba Trilha: o que o usuário já aprendeu, montado das conversas concluídas.
struct TrilhaView: View {
    let p: Pal
    @ObservedObject var ap = Aprendizado.shared
    @StateObject var ui = TrilhaUI()

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(p.line).frame(height: 1)
            if ap.licoes.isEmpty { vazio } else { conteudo }
        }
        .background(p.win)
        .onAppear { ap.load() }
    }

    var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Trilha").font(.system(size: Z(19), weight: .bold)).foregroundStyle(p.ink)
            Text("o que tu aprendeu fazendo").font(.system(size: Z(12.5))).foregroundStyle(p.mute).lineLimit(1)
            Spacer()
            if !ap.licoes.isEmpty {
                contador("\(ap.licoes.count)", "conversas")
                contador("\(ap.conceitos.count)", "conceitos")
            }
        }
        .padding(.horizontal, 22).padding(.top, 38).padding(.bottom, 12)
    }

    var vazio: some View {
        VStack(spacing: 12) {
            Image(systemName: "graduationcap").font(.system(size: Z(30))).foregroundStyle(p.mute)
            Text("Ainda nada por aqui").font(.system(size: Z(14), weight: .semibold)).foregroundStyle(p.ink)
            Text("Quando tu conclui uma conversa com passos, o Bento resume o que rolou\ne os conceitos aparecem aqui. Nos passos, toca em \"Por quê?\".")
                .multilineTextAlignment(.center).font(.system(size: Z(12.5))).foregroundStyle(p.mute)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var conteudo: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                let rev = ap.revisarHoje
                if !rev.isEmpty {
                    secao("Revisar hoje", "arrow.clockwise")
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(rev) { c in revisarCard(c).frame(maxHeight: .infinity, alignment: .top) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                secao("Por assunto", "square.grid.2x2")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                    ForEach(ap.categorias, id: \.nome) { cat in categoriaCard(cat.nome, cat.itens, cat.vezes) }
                }
                secao("Últimas conversas", "clock")
                VStack(spacing: 8) {
                    ForEach(ap.licoes.prefix(12)) { l in licaoCard(l) }
                }
            }
            .padding(22)
        }
    }

    func contador(_ n: String, _ t: String) -> some View {
        HStack(spacing: 4) {
            Text(n).font(.system(size: Z(12), weight: .bold)).foregroundStyle(p.ink)
            Text(t).font(.system(size: Z(12))).foregroundStyle(p.mute)
        }
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(p.panel2))
        .fixedSize()
    }

    func secao(_ t: String, _ sym: String) -> some View {
        Label(t, systemImage: sym).font(.system(size: Z(13), weight: .bold)).foregroundStyle(p.ink)
    }

    func card<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        v().padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18).fill(p.panel))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(p.line, lineWidth: 1))
    }

    func revisarCard(_ c: ConceitoTrilha) -> some View {
        card {
            VStack(alignment: .leading, spacing: 6) {
                Text(c.categoria.uppercased()).font(.system(size: Z(10), weight: .bold)).foregroundStyle(p.lacca)
                Text(c.nome).font(.system(size: Z(14), weight: .semibold)).foregroundStyle(p.ink)
                Text(c.explicacoes.last ?? "").font(.system(size: Z(12))).foregroundStyle(p.mute)
                    .fixedSize(horizontal: false, vertical: true)
                Text("visto \(rel(c.primeira))").font(.system(size: Z(10.5))).foregroundStyle(p.mute)
            }
        }
    }

    func nivelPill(_ n: Nivel) -> some View {
        let cor = n == .manjo ? p.ok : n == .pratiquei ? p.amber : p.mute
        return HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(i < n.passos ? cor : p.line).frame(width: 14, height: 5)
            }
            Text(n.rawValue).font(.system(size: Z(10.5), weight: .semibold)).foregroundStyle(cor)
        }
    }

    func categoriaCard(_ nome: String, _ itens: [ConceitoTrilha], _ vezes: Int) -> some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(nome).font(.system(size: Z(14), weight: .bold)).foregroundStyle(p.ink)
                    Spacer()
                    nivelPill(Nivel.de(vezes))
                }
                ForEach(itens.prefix(8)) { c in conceitoRow(c) }
                if itens.count > 8 {
                    Text("+\(itens.count - 8) conceitos").font(.system(size: Z(11))).foregroundStyle(p.mute)
                }
            }
        }
    }

    func conceitoRow(_ c: ConceitoTrilha) -> some View {
        let aberto = ui.open.contains(c.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(c.nome).font(.system(size: Z(12.5), weight: .medium)).foregroundStyle(p.ink).lineLimit(1)
                Spacer(minLength: 6)
                Text("\(c.vezes)×").font(.system(size: Z(11), weight: .semibold, design: .rounded)).foregroundStyle(p.mute)
                Image(systemName: "chevron.right").font(.system(size: Z(8), weight: .bold)).foregroundStyle(p.mute)
                    .rotationEffect(.degrees(aberto ? 90 : 0))
            }
            if aberto {
                ForEach(c.explicacoes.suffix(3), id: \.self) { e in
                    Text(e).font(.system(size: Z(11.5))).foregroundStyle(p.mute).fixedSize(horizontal: false, vertical: true)
                }
                Text("em \(c.pastas.prefix(4).joined(separator: ", ")) · último \(rel(c.ultima))")
                    .font(.system(size: Z(10.5))).foregroundStyle(p.mute)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(aberto ? p.panel2 : .clear))
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.18)) {
                if aberto { ui.open.remove(c.id) } else { ui.open.insert(c.id) }
            }
        }
    }

    func licaoCard(_ l: Licao) -> some View {
        card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(l.titulo).font(.system(size: Z(13), weight: .semibold)).foregroundStyle(p.ink).lineLimit(1)
                    Spacer()
                    Text(rel(l.date)).font(.system(size: Z(10.5))).foregroundStyle(p.mute)
                }
                if !l.resumo.isEmpty {
                    Text(l.resumo).font(.system(size: Z(12))).foregroundStyle(p.mute).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    ForEach(l.conceitos, id: \.self) { c in
                        Text(c.nome).font(.system(size: Z(11), weight: .medium))
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .background(Capsule().fill(p.laccaSoft)).foregroundStyle(p.lacca)
                    }
                }
                if let cmd = l.comando {
                    Text(cmd).font(.system(size: Z(11.5), design: .monospaced)).foregroundStyle(p.ink)
                        .textSelection(.enabled).lineLimit(3)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(p.panel2))
                }
            }
        }
    }

    func rel(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.unitsStyle = .full
        return f.localizedString(for: d, relativeTo: Date())
    }
}
