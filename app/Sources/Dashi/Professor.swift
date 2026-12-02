import Foundation
import Combine

/// Gera as explicações do "por quê?" e o resumo de cada conversa concluída.
/// Roda um `claude -p` à parte (mesmo jeito do Titler); a conversa em si não muda.
@MainActor
final class Professor: ObservableObject {
    static let shared = Professor()
    /// passos com explicação sendo gerada
    @Published var pending: Set<String> = []
    /// passos onde a explicação falhou (mostra "tentar de novo")
    @Published var failed: Set<String> = []

    static let categorias = ["Git", "Terminal", "Shopify/Liquid", "Nuvemshop", "HTML/CSS", "JavaScript",
                             "Swift/macOS", "Deploy/Cloudflare", "APIs e dados", "Claude Code", "Outros"]

    private static let quem = """
    O usuário é dev web (HTML, CSS, JavaScript, temas de e-commerce). \
    Ele não tem tempo de estudar e aprende vendo o que o Claude Code faz nas demandas do dia. \
    Escreva em português do Brasil, tom de conversa, tratando por "tu", frases curtas e concretas. \
    Nunca use travessão, markdown nem emoji.
    """

    // MARK: por quê?

    func explicar(_ it: ChatItem, in c: Conversation) {
        guard it.explicacao == nil, !pending.contains(it.id) else { return }
        pending.insert(it.id); failed.remove(it.id)
        let pedido = c.items.last(where: { $0.kind == .user && $0.date <= it.date })?.text ?? c.title
        let prompt = """
        \(Self.quem)

        Explique este passo que o Claude Code executou. Responda com exatamente 3 linhas, neste formato:
        O que faz: ...
        Por que aqui: ...
        Quando usar: ...

        Se tiver um comando ou flag pouco óbvio, explique o pedaço principal dele.

        Pedido do usuário nessa conversa: \(pedido.prefix(600))
        Pasta: \(c.cwd)
        Ferramenta: \(it.toolName ?? "?")
        Título: \(it.title ?? "")
        Detalhe: \(it.detail ?? "")
        Conteúdo: \((it.body ?? "").prefix(1500))
        Resultado (início): \((it.result ?? "").prefix(600))
        """
        let id = it.id
        Self.run(prompt, model: "haiku") { [weak self] out in
            guard let self else { return }
            self.pending.remove(id)
            let t = (out ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard t.count > 20, !t.lowercased().contains("not logged") else { self.failed.insert(id); return }
            c.setExplicacao(id, t)
        }
    }

    // MARK: resumo ao concluir

    func resumir(_ c: Conversation) {
        let tools = c.items.filter { $0.kind == .tool }
        guard tools.count >= 2 else { return }
        let passos = tools.suffix(70).map { t in
            "- [\(t.toolName ?? "?")] \(t.title ?? "") | \((t.detail ?? "").oneLine)\(t.isError ? " (deu erro)" : "")"
        }.joined(separator: "\n")
        let pedido = c.items.first(where: { $0.kind == .user })?.text ?? ""
        let fim = c.items.last(where: { $0.kind == .text && !$0.text.isEmpty })?.text ?? ""
        let prompt = """
        \(Self.quem)

        Abaixo está uma conversa de trabalho que ele concluiu. Tire dela o que vale ele aprender.
        Responda SÓ com um JSON válido, sem nada antes ou depois:
        {"resumo": "1 frase do que foi feito", "conceitos": [{"nome": "nome curto do conceito ou ferramenta", "categoria": "uma de: \(Self.categorias.joined(separator: ", "))", "explicacao": "1 ou 2 frases: o que é e como apareceu aqui"}], "comando": "o comando ou trecho mais útil pra ele guardar, ou vazio"}
        Escolha 2 ou 3 conceitos reais e reaproveitáveis (ex: git tag, swift build, metafield, fetch, launchctl). Nada genérico como "ler arquivo".

        Título: \(c.title)
        Pasta: \(c.cwd)
        Pedido inicial: \(pedido.prefix(800))
        Passos:
        \(passos)
        Resposta final do Claude (início): \(fim.prefix(800))
        """
        let titulo = c.title, pasta = c.folderName, id = c.id
        Self.run(prompt, model: "sonnet") { out in
            guard let out, let a = out.firstIndex(of: "{"), let b = out.lastIndex(of: "}"),
                  let d = String(out[a...b]).data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
            let cs = (o["conceitos"] as? [[String: Any]] ?? []).compactMap { x -> Conceito? in
                guard let n = x["nome"] as? String, !n.isEmpty else { return nil }
                var cat = x["categoria"] as? String ?? "Outros"
                if !Self.categorias.contains(cat) { cat = "Outros" }
                return Conceito(nome: n, categoria: cat, explicacao: x["explicacao"] as? String ?? "")
            }
            guard !cs.isEmpty else { return }
            let cmd = (o["comando"] as? String).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            let l = Licao(id: id, date: Date(), titulo: titulo, pasta: pasta,
                          resumo: o["resumo"] as? String ?? "", conceitos: cs, comando: cmd)
            Aprendizado.shared.add(l)
            Notifier.shared.postLicao(l)
        }
    }

    // MARK: processo

    static func run(_ prompt: String, model: String, done: @escaping @MainActor (String?) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ClaudeEnv.shared.claudePath)
        p.arguments = ["-p", "--model", model, "--tools", "", "--strict-mcp-config",
                       "--setting-sources", "", "--no-session-persistence"]
        p.currentDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        var e = ProcessInfo.processInfo.environment
        e["PATH"] = ClaudeEnv.shared.path
        e["BENTO_TITLE"] = "1"
        e.removeValue(forKey: "DASHI_TAB")
        p.environment = e
        let inP = Pipe(), outP = Pipe()
        p.standardInput = inP; p.standardOutput = outP; p.standardError = Pipe()
        p.terminationHandler = { proc in
            let d = outP.fileHandleForReading.readDataToEndOfFile()
            let t = proc.terminationStatus == 0 ? String(data: d, encoding: .utf8) : nil
            DispatchQueue.main.async { MainActor.assumeIsolated { done(t) } }
        }
        do {
            try p.run()
            inP.fileHandleForWriting.write(prompt.data(using: .utf8)!)
            try? inP.fileHandleForWriting.close()
        } catch {
            DispatchQueue.main.async { MainActor.assumeIsolated { done(nil) } }
        }
    }
}

extension Conversation {
    func setExplicacao(_ itemId: String, _ t: String) {
        guard let i = items.firstIndex(where: { $0.id == itemId }) else { return }
        items[i].explicacao = t
        ChatStore.shared.saveSoon()
    }
}
