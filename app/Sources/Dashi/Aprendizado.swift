import Foundation
import Combine

// MARK: - o que o usuário aprendeu fazendo (um cartão por conversa concluída)

struct Conceito: Codable, Hashable {
    var nome: String
    var categoria: String
    var explicacao: String
}

struct Licao: Codable, Identifiable {
    /// id da conversa (concluir de novo substitui)
    var id: String
    var date: Date
    var titulo: String
    var pasta: String
    var resumo: String
    var conceitos: [Conceito]
    var comando: String?
}

/// Um conceito somado em todas as conversas.
struct ConceitoTrilha: Identifiable {
    var id: String { categoria + "/" + nome.lowercased() }
    var nome: String
    var categoria: String
    var explicacoes: [String]
    var datas: [Date]
    var pastas: [String]
    var vezes: Int { datas.count }
    var primeira: Date { datas.min() ?? Date() }
    var ultima: Date { datas.max() ?? Date() }
}

enum Nivel: String {
    case vi = "vi", pratiquei = "pratiquei", manjo = "manjo"
    static func de(_ n: Int) -> Nivel { n >= 10 ? .manjo : n >= 3 ? .pratiquei : .vi }
    var passos: Int { self == .vi ? 1 : self == .pratiquei ? 2 : 3 }
}

@MainActor
final class Aprendizado: ObservableObject {
    static let shared = Aprendizado()
    @Published private(set) var licoes: [Licao] = []

    static let file = ChatStore.file.deletingLastPathComponent().appendingPathComponent("aprendizado.jsonl")

    private let enc: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    private let dec: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    private init() { load() }

    func load() {
        guard let s = try? String(contentsOf: Self.file, encoding: .utf8) else { licoes = []; return }
        var byId: [String: Licao] = [:]
        var order: [String] = []
        for line in s.split(separator: "\n") {
            guard let d = line.data(using: .utf8), let l = try? dec.decode(Licao.self, from: d) else { continue }
            if byId[l.id] == nil { order.append(l.id) }
            byId[l.id] = l
        }
        licoes = order.compactMap { byId[$0] }.sorted { $0.date > $1.date }
    }

    func add(_ l: Licao) {
        guard let d = try? enc.encode(l), var line = String(data: d, encoding: .utf8) else { return }
        line += "\n"
        if let h = try? FileHandle(forWritingTo: Self.file) {
            h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
        } else {
            try? line.write(to: Self.file, atomically: true, encoding: .utf8)
        }
        load()
    }

    // MARK: agregados pra Trilha

    var conceitos: [ConceitoTrilha] {
        var m: [String: ConceitoTrilha] = [:]
        for l in licoes {
            for c in l.conceitos {
                let k = c.categoria + "/" + c.nome.lowercased()
                var t = m[k] ?? ConceitoTrilha(nome: c.nome, categoria: c.categoria, explicacoes: [], datas: [], pastas: [])
                if !t.explicacoes.contains(c.explicacao) { t.explicacoes.append(c.explicacao) }
                t.datas.append(l.date)
                if !t.pastas.contains(l.pasta) { t.pastas.append(l.pasta) }
                m[k] = t
            }
        }
        return Array(m.values)
    }

    /// categorias com mais uso primeiro
    var categorias: [(nome: String, itens: [ConceitoTrilha], vezes: Int)] {
        Dictionary(grouping: conceitos, by: \.categoria)
            .map { (nome: $0.key, itens: $0.value.sorted { $0.vezes != $1.vezes ? $0.vezes > $1.vezes : $0.ultima > $1.ultima },
                    vezes: $0.value.reduce(0) { $0 + $1.vezes }) }
            .sorted { $0.vezes != $1.vezes ? $0.vezes > $1.vezes : $0.nome < $1.nome }
    }

    /// repetição espaçada simples: conceitos vistos pela primeira vez há 1, 3 ou 7 dias
    var revisarHoje: [ConceitoTrilha] {
        let cal = Calendar.current
        let hoje = cal.startOfDay(for: Date())
        return conceitos
            .filter { c in
                let d = cal.dateComponents([.day], from: cal.startOfDay(for: c.primeira), to: hoje).day ?? 0
                return [1, 3, 7].contains(d)
            }
            .sorted { $0.primeira > $1.primeira }
            .prefix(3).map { $0 }
    }
}
