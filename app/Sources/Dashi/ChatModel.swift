import AppKit
import Combine

// MARK: - itens da conversa

enum ItemKind: String, Codable { case user, text, tool, ask, note }

struct AskOption: Codable, Hashable { var label: String; var detail: String? }

struct ChatItem: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var kind: ItemKind
    var text = ""
    var date = Date()
    // texto ao vivo (stream)
    var live = false
    var msgKey: String?
    // ferramenta
    var toolId: String?
    var toolName: String?
    var title: String?
    var detail: String?
    var body: String?
    var result: String?
    var isError = false
    var finished = false
    // pergunta (permissão ou AskUserQuestion)
    var requestId: String?
    var options: [AskOption]?
    var answer: String?
    var isQuestion = false
    var rawInput: Data?
    var suggestions: Data?
    // aprendizado: explicação do "por quê?"
    var explicacao: String?
    // conversa: mandou com ele trabalhando, citação, reações (♥ por parágrafo)
    var queued: Bool?
    var quote: String?
    var hearts: [Int]?
}

enum ChatState: String, Codable { case idle, working, attention, done }

// MARK: - conversa

@MainActor
final class Conversation: ObservableObject, Identifiable {
    let id: String
    @Published var title: String
    @Published var sushiId: String
    @Published var cwd: String
    @Published var renamed: Bool
    @Published var sessionId: String?
    @Published var items: [ChatItem] = []
    @Published var state: ChatState = .idle
    @Published var updated: Date
    @Published var model: String?
    @Published var unread = false
    /// nível de raciocínio (--effort): nil = médio (padrão do Bento)
    @Published var effort: String?
    /// subagentes (ferramenta Agent/Task) disparados nessa conversa
    @Published var agents: [SubAgent] = []
    /// já ganhou nome automático (cliente · demanda)
    var autoTitled = false
    private var titling = false
    private var effortDirty = false

    var sushi: Sushi { Sushi.byId(sushiId) }
    var commands: [String] = []

    private var proc: Process?
    private var stdin: FileHandle?
    private var buffer = Data()
    private var errTail = ""
    private var currentMsg: String?
    private var stopping = false

    init(id: String = UUID().uuidString, sushi: Sushi, cwd: String) {
        self.id = id
        self.sushiId = sushi.id
        self.title = sushi.name
        self.cwd = cwd
        self.renamed = false
        self.updated = Date()
    }

    var folderName: String {
        cwd == NSHomeDirectory() ? "Início" : (cwd as NSString).lastPathComponent
    }

    var preview: String {
        guard let last = items.last(where: { $0.kind != .note }) else { return "Conversa nova" }
        switch last.kind {
        case .user: return "Você: " + last.text.oneLine
        case .text: return last.text.oneLine
        case .tool: return last.title ?? "Usou uma ferramenta"
        case .ask: return last.answer == nil ? (last.title ?? "Esperando você") : (last.title ?? "")
        case .note: return last.text
        }
    }

    var pendingAsks: Int { items.filter { $0.kind == .ask && $0.answer == nil }.count }

    func setFolder(_ path: String) {
        guard sessionId == nil, items.isEmpty else { return }
        cwd = path
        if !renamed { title = path == NSHomeDirectory() ? sushi.name : (path as NSString).lastPathComponent }
        ChatStore.shared.saveSoon()
    }

    // MARK: enviar

    func send(_ text: String, quote: String? = nil) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        var it = ChatItem(kind: .user, text: t)
        if state == .working || state == .attention { it.queued = true }
        it.quote = quote
        items.append(it)
        Sounds.message("enviar")
        updated = Date()
        state = .working
        ensureProcess()
        var content = t
        if let q = quote {
            let citado = q.components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
            content = "Respondendo a este trecho seu:\n" + citado + "\n\n" + t
        }
        write(["type": "user", "message": ["role": "user", "content": content]])
        autoTitle()
        ChatStore.shared.saveSoon()
    }

    /// reação rápida: só marca no Bento, não manda nada pro Claude
    func toggleHeart(_ itemId: String, part: Int) {
        guard let i = items.firstIndex(where: { $0.id == itemId }) else { return }
        var h = items[i].hearts ?? []
        if let k = h.firstIndex(of: part) { h.remove(at: k) } else { h.append(part) }
        items[i].hearts = h.isEmpty ? nil : h
        ChatStore.shared.saveSoon()
    }

    func interrupt() {
        guard proc?.isRunning == true else { return }
        write(["type": "control_request", "request_id": UUID().uuidString, "request": ["subtype": "interrupt"]])
        for i in items.indices where items[i].kind == .ask && items[i].answer == nil {
            items[i].answer = "Cancelado"
        }
    }

    /// Resposta a um card de pergunta. `option` = rótulo escolhido.
    func answer(_ itemId: String, option: String) {
        guard let i = items.firstIndex(where: { $0.id == itemId }), items[i].answer == nil,
              let rid = items[i].requestId else { return }
        items[i].answer = option
        let input = items[i].rawInput.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
        var resp: [String: Any]
        if items[i].isQuestion {
            var updated = input
            var answers: [String: String] = [:]
            if let qs = input["questions"] as? [[String: Any]], let q = qs.first?["question"] as? String { answers[q] = option }
            updated["answers"] = answers
            resp = ["behavior": "allow", "updatedInput": updated]
        } else if option == "Não" {
            resp = ["behavior": "deny", "message": "O usuário negou pelo Bento."]
        } else {
            resp = ["behavior": "allow", "updatedInput": input]
            if option == "Sempre pode", let s = items[i].suggestions,
               let arr = try? JSONSerialization.jsonObject(with: s) as? [Any] {
                resp["updatedPermissions"] = arr
            }
        }
        write(["type": "control_response", "response": ["subtype": "success", "request_id": rid, "response": resp]])
        if pendingAsks == 0 { state = .working }
        ChatStore.shared.saveSoon()
    }

    func setEffort(_ e: String?) {
        guard e != effort else { return }
        effort = e
        ChatStore.shared.saveSoon()
        // o processo só lê --effort ao abrir: reabre (com --resume) na próxima mensagem
        if state == .working || state == .attention { effortDirty = true } else if proc != nil { stop() }
    }

    /// Dá à conversa o nome da tarefa ("Cliente · demanda") com um Haiku rápido.
    func autoTitle() {
        guard !renamed, !autoTitled, !titling else { return }
        let msgs = items.filter { $0.kind == .user }.map(\.text)
        let joined = msgs.prefix(3).joined(separator: "\n---\n")
        guard joined.count >= 12 else { return } // "oi" não diz nada: espera a próxima
        titling = true
        let prompt = """
        Dê um título curto pra essa conversa de trabalho, no formato "Cliente · demanda" \
        (ou "Pessoa · demanda" se for de uma pessoa). Máximo 6 palavras, em português, sem aspas, \
        sem travessão, sem ponto final. Se não tiver cliente nem pessoa, só a demanda.
        Clientes e projetos conhecidos: \(Titler.known)
        Responda só o título.

        Mensagem(ns) do usuário:
        \(String(joined.prefix(1500)))
        """
        Titler.run(prompt) { [weak self] t in
            guard let self else { return }
            self.titling = false
            guard let t, !self.renamed else { return }
            self.title = t
            self.autoTitled = true
            ChatStore.shared.saveSoon()
        }
    }

    func stop() {
        stopping = true
        proc?.terminate()
        proc = nil
    }

    // MARK: processo

    private func ensureProcess() {
        if proc?.isRunning == true { return }
        stopping = false
        let p = Process()
        let env = ClaudeEnv.shared
        p.executableURL = URL(fileURLWithPath: env.claudePath)
        var args = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                    "--include-partial-messages", "--permission-prompt-tool", "stdio"]
        if Prefs.shared.skipPermissions { args.append("--dangerously-skip-permissions") }
        if Prefs.shared.chrome { args.append("--chrome") }
        args += ["--effort", effort ?? "medium"] // médio = padrão do Bento
        if let s = sessionId { args += ["--resume", s] }
        p.arguments = args
        p.currentDirectoryURL = URL(fileURLWithPath: FileManager.default.fileExists(atPath: cwd) ? cwd : NSHomeDirectory())
        var e = ProcessInfo.processInfo.environment
        e["PATH"] = env.path
        e["TERM_PROGRAM"] = "Dashi"
        e["BENTO_CHAT"] = "1"
        e.removeValue(forKey: "DASHI_TAB")
        p.environment = e
        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = errPipe
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.consume(d) } }
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard !d.isEmpty, let s = String(data: d, encoding: .utf8) else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard let self else { return }
                self.errTail = String((self.errTail + s).suffix(600))
            } }
        }
        p.terminationHandler = { [weak self] pr in
            let code = pr.terminationStatus
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.ended(pr, code: code) } }
        }
        do {
            try p.run()
            proc = p
            stdin = inPipe.fileHandleForWriting
        } catch {
            items.append(ChatItem(kind: .note, text: "Não consegui abrir o claude: \(error.localizedDescription)"))
            state = .idle
        }
    }

    private func ended(_ p: Process, code: Int32) {
        guard p === proc || proc == nil else { return }
        proc = nil; stdin = nil
        // agentes em segundo plano morrem junto com o processo
        for a in agents.indices where agents[a].status == .running { agents[a].finish(.stopped, summary: agents[a].lastText ?? "") }
        if stopping { return }
        if state == .working || state == .attention {
            let tail = errTail.trimmingCharacters(in: .whitespacesAndNewlines)
            items.append(ChatItem(kind: .note, text: "O Claude parou (código \(code))" + (tail.isEmpty ? "" : ": " + tail.oneLine)))
            state = .idle
        }
        for i in items.indices where items[i].live { items[i].live = false }
    }

    private func write(_ obj: [String: Any]) {
        guard let h = stdin, var d = try? JSONSerialization.data(withJSONObject: obj) else { return }
        d.append(0x0a)
        try? h.write(contentsOf: d)
    }

    private func consume(_ d: Data) {
        guard !d.isEmpty else { return }
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 0x0a) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            handle(o)
        }
    }

    // MARK: eventos do claude

    private func handle(_ o: [String: Any]) {
        let type = o["type"] as? String ?? ""
        switch type {
        case "system" where agentEvent(o):
            break
        case "system":
            if o["subtype"] as? String == "init" {
                if let s = o["session_id"] as? String { sessionId = s }
                if let m = o["model"] as? String { model = m }
                if let c = o["slash_commands"] as? [String] { commands = c }
                ChatStore.shared.saveSoon()
            }
        case "stream_event":
            guard let ev = o["event"] as? [String: Any], o["parent_tool_use_id"] is NSNull || o["parent_tool_use_id"] == nil else { return }
            streamEvent(ev)
        case "assistant":
            if let pid = o["parent_tool_use_id"] as? String, let msg = o["message"] as? [String: Any] {
                agentAssistant(pid, msg); return
            }
            guard o["parent_tool_use_id"] is NSNull || o["parent_tool_use_id"] == nil,
                  let msg = o["message"] as? [String: Any] else { return }
            assistant(msg)
        case "user":
            guard let msg = o["message"] as? [String: Any], let content = msg["content"] as? [[String: Any]] else { return }
            for b in content where b["type"] as? String == "tool_result" {
                toolResult(b)
            }
        case "control_request":
            controlRequest(o)
        case "control_cancel_request":
            if let rid = o["request_id"] as? String, let i = items.firstIndex(where: { $0.requestId == rid && $0.answer == nil }) {
                items[i].answer = "Cancelado"
            }
        case "result":
            for i in items.indices where items[i].live { items[i].live = false }
            for i in items.indices where items[i].kind == .tool && !items[i].finished { items[i].finished = true }
            if o["is_error"] as? Bool == true, let r = o["result"] as? String, !r.isEmpty {
                items.append(ChatItem(kind: .note, text: r.oneLine))
            }
            if o["subtype"] as? String == "error_during_execution", (o["result"] as? String ?? "").isEmpty {
                items.append(ChatItem(kind: .note, text: "Interrompido"))
            }
            updated = Date()
            let viewing = ChatStore.shared.selectedId == id && NSApp.isActive
            state = viewing ? .idle : .done
            if !viewing { unread = true }
            if Prefs.shared.finishSound { Sounds.play() }
            if !viewing {
                let last = items.last(where: { $0.kind == .text && !$0.text.isEmpty })?.text.oneLine
                Notifier.shared.post(conv: self, title: "\(title) terminou", body: last ?? "Pronto!")
            }
            if effortDirty { effortDirty = false; stop() }
            ChatStore.shared.saveSoon()
        default:
            break
        }
    }

    private func streamEvent(_ ev: [String: Any]) {
        switch ev["type"] as? String {
        case "message_start":
            currentMsg = (ev["message"] as? [String: Any])?["id"] as? String
        case "content_block_start":
            guard let cb = ev["content_block"] as? [String: Any], cb["type"] as? String == "text",
                  let idx = ev["index"] as? Int else { return }
            // balão novo do Claude: som de mensagem recebida (só na conversa aberta; fora dela fica o aviso)
            if ChatStore.shared.selectedId == id && NSApp.isActive { Sounds.message("receber") }
            var it = ChatItem(kind: .text)
            it.live = true
            it.msgKey = "\(currentMsg ?? "")#\(idx)"
            items.append(it)
        case "content_block_delta":
            guard let delta = ev["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                  let t = delta["text"] as? String, let idx = ev["index"] as? Int else { return }
            let key = "\(currentMsg ?? "")#\(idx)"
            if let i = items.lastIndex(where: { $0.msgKey == key }) { items[i].text += t }
        default:
            break
        }
    }

    private func assistant(_ msg: [String: Any]) {
        let mid = msg["id"] as? String ?? ""
        guard let content = msg["content"] as? [[String: Any]] else { return }
        for b in content {
            switch b["type"] as? String {
            case "text":
                let t = b["text"] as? String ?? ""
                if let i = items.firstIndex(where: { $0.live && ($0.msgKey ?? "").hasPrefix(mid + "#") }) {
                    items[i].text = t
                    items[i].live = false
                } else if !t.isEmpty {
                    items.append(ChatItem(kind: .text, text: t))
                }
            case "tool_use":
                guard let tid = b["id"] as? String, !items.contains(where: { $0.toolId == tid }) else { continue }
                let name = b["name"] as? String ?? "?"
                let input = b["input"] as? [String: Any] ?? [:]
                if name == "AskUserQuestion" { continue } // vira card de pergunta pelo control_request
                var it = ChatItem(kind: .tool)
                it.toolId = tid
                it.toolName = name
                let d = ToolDescriber.describe(name, input)
                it.title = d.title; it.detail = d.detail; it.body = d.body
                items.append(it)
                if name == "Agent" || name == "Task", !agents.contains(where: { $0.id == tid }) {
                    agents.append(SubAgent(id: tid, name: (input["description"] as? String) ?? "Ajudante",
                                           kind: input["subagent_type"] as? String, prompt: input["prompt"] as? String))
                }
            default:
                break
            }
        }
        updated = Date()
    }

    private func toolResult(_ b: [String: Any]) {
        guard let tid = b["tool_use_id"] as? String, let i = items.firstIndex(where: { $0.toolId == tid }) else { return }
        var text = ""
        if let s = b["content"] as? String { text = s }
        else if let arr = b["content"] as? [[String: Any]] {
            text = arr.compactMap { $0["text"] as? String }.joined(separator: "\n")
        }
        items[i].result = String(text.prefix(6000))
        items[i].isError = b["is_error"] as? Bool ?? false
        items[i].finished = true
        // agente síncrono: o tool_result É o resultado (o assíncrono só diz "launched" e avisa depois)
        if let a = agents.firstIndex(where: { $0.id == tid }), agents[a].status == .running,
           !text.hasPrefix("Async agent launched") {
            agents[a].finish(items[i].isError ? .failed : .done, summary: text)
        }
    }

    // MARK: subagentes

    /// eventos system de tarefa (task_started / task_progress / task_notification); true = consumido
    private func agentEvent(_ o: [String: Any]) -> Bool {
        let sub = o["subtype"] as? String ?? ""
        guard sub.hasPrefix("task_"), let tid = o["tool_use_id"] as? String else { return false }
        if !agents.contains(where: { $0.id == tid }), sub == "task_started" {
            agents.append(SubAgent(id: tid, name: o["description"] as? String ?? "Ajudante",
                                   kind: o["subagent_type"] as? String, prompt: o["prompt"] as? String))
        }
        guard let a = agents.firstIndex(where: { $0.id == tid }) else { return true }
        if let u = o["usage"] as? [String: Any] {
            if let t = u["total_tokens"] as? Int { agents[a].tokens = t }
            if let n = u["tool_uses"] as? Int { agents[a].toolUses = n }
        }
        switch sub {
        case "task_started":
            agents[a].taskId = o["task_id"] as? String
        case "task_notification":
            let st = o["status"] as? String ?? "completed"
            agents[a].finish(st == "completed" ? .done : st == "killed" || st == "stopped" ? .stopped : .failed,
                             summary: o["summary"] as? String ?? "")
            ChatStore.shared.saveSoon()
        default: break
        }
        return true
    }

    private func agentAssistant(_ pid: String, _ msg: [String: Any]) {
        guard let a = agents.firstIndex(where: { $0.id == pid }), let content = msg["content"] as? [[String: Any]] else { return }
        for b in content where b["type"] as? String == "tool_use" {
            let id = b["id"] as? String ?? UUID().uuidString
            guard !agents[a].steps.contains(where: { $0.id == id }) else { continue }
            let d = ToolDescriber.describe(b["name"] as? String ?? "?", b["input"] as? [String: Any] ?? [:])
            agents[a].steps.append(AgentStep(id: id, title: d.title))
        }
        if let t = content.last(where: { $0["type"] as? String == "text" })?["text"] as? String, !t.isEmpty {
            agents[a].lastText = String(t.prefix(2000))
        }
    }

    private func controlRequest(_ o: [String: Any]) {
        guard let rid = o["request_id"] as? String, let req = o["request"] as? [String: Any],
              req["subtype"] as? String == "can_use_tool" else { return }
        let name = req["tool_name"] as? String ?? "?"
        let input = req["input"] as? [String: Any] ?? [:]
        var it = ChatItem(kind: .ask)
        it.requestId = rid
        it.rawInput = try? JSONSerialization.data(withJSONObject: input)
        if name == "AskUserQuestion", let q = (input["questions"] as? [[String: Any]])?.first {
            it.isQuestion = true
            it.title = q["question"] as? String ?? "Pergunta"
            it.options = (q["options"] as? [[String: Any]] ?? []).map {
                AskOption(label: $0["label"] as? String ?? "?", detail: $0["description"] as? String)
            }
        } else {
            let d = ToolDescriber.describe(name, input)
            it.title = ToolDescriber.askTitle(name)
            it.detail = d.detail ?? d.title
            it.body = d.body
            it.options = [AskOption(label: "Pode"), AskOption(label: "Sempre pode"), AskOption(label: "Não")]
            if let s = req["permission_suggestions"] { it.suggestions = try? JSONSerialization.data(withJSONObject: s) }
        }
        items.append(it)
        state = .attention
        updated = Date()
        if !(NSApp.isActive && ChatStore.shared.selectedId == id) {
            unread = true
            Notifier.shared.post(conv: self, title: "\(title) está esperando você", body: it.title ?? "Tem uma pergunta pra você")
        }
        ChatStore.shared.saveSoon()
    }

    // MARK: persistência

    struct Snapshot: Codable {
        var id, title, sushiId, cwd: String
        var renamed: Bool
        var sessionId, model: String?
        var effort: String?
        var autoTitled: Bool?
        var agents: [SubAgent]?
        var updated: Date
        var items: [ChatItem]
    }

    var snapshot: Snapshot {
        var its = items.suffix(400).map { it -> ChatItem in
            var c = it; c.live = false
            if c.kind == .ask && c.answer == nil { c.answer = "Sem resposta" }
            return c
        }
        if its.isEmpty { its = [] }
        return Snapshot(id: id, title: title, sushiId: sushiId, cwd: cwd, renamed: renamed,
                        sessionId: sessionId, model: model, effort: effort, autoTitled: autoTitled, agents: agents.isEmpty ? nil : Array(agents.suffix(30)), updated: updated, items: its)
    }

    convenience init(_ s: Snapshot) {
        self.init(id: s.id, sushi: Sushi.byId(s.sushiId), cwd: s.cwd)
        title = s.title; renamed = s.renamed; sessionId = s.sessionId; model = s.model
        updated = s.updated; items = s.items; effort = s.effort; autoTitled = s.autoTitled ?? false
        agents = (s.agents ?? []).map { var a = $0; if a.status == .running { a.status = .stopped; a.end = a.end ?? s.updated }; return a }
    }

    var isRunning: Bool { proc?.isRunning == true }
}

// MARK: - como cada ferramenta aparece

enum ToolDescriber {
    static func describe(_ name: String, _ i: [String: Any]) -> (title: String, detail: String?, body: String?) {
        func base(_ k: String) -> String { ((i[k] as? String ?? "") as NSString).lastPathComponent }
        switch name {
        case "Bash":
            let desc = i["description"] as? String
            return (desc ?? "Rodou um comando", i["command"] as? String, nil)
        case "Read": return ("Leu \(base("file_path"))", i["file_path"] as? String, nil)
        case "Edit", "MultiEdit":
            var body = ""
            let edits = (i["edits"] as? [[String: Any]]) ?? [i]
            for e in edits.prefix(6) {
                for l in (e["old_string"] as? String ?? "").split(separator: "\n", omittingEmptySubsequences: false).prefix(40) { body += "-\(l)\n" }
                for l in (e["new_string"] as? String ?? "").split(separator: "\n", omittingEmptySubsequences: false).prefix(40) { body += "+\(l)\n" }
            }
            return ("Editou \(base("file_path"))", i["file_path"] as? String, body)
        case "Write":
            let c = i["content"] as? String ?? ""
            return ("Criou \(base("file_path"))", i["file_path"] as? String,
                    c.split(separator: "\n", omittingEmptySubsequences: false).prefix(60).map { "+\($0)" }.joined(separator: "\n"))
        case "Grep": return ("Procurou \"\(i["pattern"] as? String ?? "")\"", i["path"] as? String, nil)
        case "Glob": return ("Listou arquivos", i["pattern"] as? String, nil)
        case "WebFetch": return ("Abriu uma página", i["url"] as? String, nil)
        case "WebSearch": return ("Pesquisou na web", i["query"] as? String, nil)
        case "Task", "Agent": return ("Chamou um ajudante", i["description"] as? String, i["prompt"] as? String)
        case "TodoWrite":
            let todos = (i["todos"] as? [[String: Any]] ?? []).map { t -> String in
                let st = t["status"] as? String ?? ""
                return (st == "completed" ? "✓ " : st == "in_progress" ? "▸ " : "○ ") + (t["content"] as? String ?? "")
            }
            return ("Atualizou o plano", "\(todos.count) itens", todos.joined(separator: "\n"))
        case "Skill": return ("Usou a skill \(i["skill"] as? String ?? "")", nil, nil)
        default:
            if name.hasPrefix("mcp__") {
                let parts = name.split(separator: "_").map(String.init).filter { !$0.isEmpty }
                return ("Usou \(parts.last ?? name)", parts.dropFirst().first, compactJSON(i))
            }
            return ("Usou \(name)", nil, compactJSON(i))
        }
    }

    static func askTitle(_ name: String) -> String {
        switch name {
        case "Bash": return "Posso rodar esse comando?"
        case "Edit", "MultiEdit": return "Posso editar esse arquivo?"
        case "Write": return "Posso criar esse arquivo?"
        case "WebFetch": return "Posso abrir essa página?"
        default: return "Posso usar \(name.hasPrefix("mcp__") ? (name.split(separator: "_").last.map(String.init) ?? name) : name)?"
        }
    }

    private static func compactJSON(_ i: [String: Any]) -> String? {
        guard !i.isEmpty, let d = try? JSONSerialization.data(withJSONObject: i, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        return String(String(data: d, encoding: .utf8)?.prefix(1500) ?? "")
    }
}

// MARK: - onde está o claude (app aberto pelo Finder não tem o PATH do shell)

final class ClaudeEnv: @unchecked Sendable {
    static let shared = ClaudeEnv()
    let claudePath: String
    let path: String
    private init() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lic", "print -r -- \"@@$(command -v claude)\"; print -r -- \"@@$PATH\""]
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        var found: [String] = []
        if (try? p.run()) != nil {
            let d = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            found = (String(data: d, encoding: .utf8) ?? "").split(separator: "\n")
                .filter { $0.hasPrefix("@@") }.map { String($0.dropFirst(2)) }
        }
        let home = NSHomeDirectory()
        claudePath = found.first.flatMap { $0.isEmpty ? nil : $0 } ?? "\(home)/.local/bin/claude"
        path = found.count > 1 && !found[1].isEmpty ? found[1]
            : "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    }
}

// MARK: - todas as conversas

@MainActor
final class ChatStore: ObservableObject {
    static let shared = ChatStore()
    @Published var conversations: [Conversation] = []
    @Published var selectedId: String?
    /// mosaico: agentes abertos lado a lado
    @Published var mosaic = false
    /// aba Trilha (aprendizado) no lugar da conversa
    @Published var trilha = false
    /// mosaico: false = conversas lado a lado, true = conversa atual + seus agentes
    @Published var mosaicAgents = UserDefaults.standard.bool(forKey: "bentoMosaicAgents") {
        didSet { if !CommandLine.arguments.contains("--mosaic-agents") { UserDefaults.standard.set(mosaicAgents, forKey: "bentoMosaicAgents") } }
    }

    /// quem entra no mosaico: os agentes ativos (rodando, trabalhando, esperando ou com novidade);
    /// se tiver menos de 2, as 4 conversas mais recentes. Máximo 6.
    var mosaicList: [Conversation] {
        let all = sorted
        var act = all.filter { $0.isRunning || $0.state != .idle || $0.unread }
        if let s = selected, !act.contains(where: { $0.id == s.id }), act.count >= 2 { act.insert(s, at: 0) }
        return Array((act.count >= 2 ? act : all).prefix(act.count >= 2 ? 6 : 4))
    }
    private var sinks: [String: AnyCancellable] = [:]
    private var saveWork: DispatchWorkItem?

    static let file: URL = {
        // BENTO_DATA_DIR: instância de teste com dados próprios (não sobrescreve as conversas reais)
        let dir = ProcessInfo.processInfo.environment["BENTO_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Bento", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("conversas.json")
    }()

    private init() {
        if let d = try? Data(contentsOf: Self.file),
           let snaps = try? JSONDecoder().decode([Conversation.Snapshot].self, from: d) {
            conversations = snaps.map(Conversation.init)
            conversations.forEach(observe)
            for c in conversations where !c.renamed && !c.autoTitled { c.autoTitle() }
        }
        selectedId = sorted.first?.id
    }

    var sorted: [Conversation] { conversations.sorted { $0.updated > $1.updated } }
    var selected: Conversation? { conversations.first { $0.id == selectedId } }
    var waitingCount: Int { conversations.filter { $0.state == .attention }.count }
    var workingCount: Int { conversations.filter { $0.state == .working || $0.state == .attention }.count }

    @discardableResult
    func newConversation(cwd: String? = nil) -> Conversation {
        // reaproveita uma conversa ainda vazia em vez de empilhar várias
        if let e = conversations.first(where: { $0.items.isEmpty && $0.sessionId == nil && !$0.isRunning }) {
            if let cwd { e.setFolder(cwd) }
            select(e.id)
            return e
        }
        let used = Set(conversations.map(\.sushiId))
        let c = Conversation(sushi: Sushi.pick(excluding: used), cwd: cwd ?? lastFolder ?? NSHomeDirectory())
        if c.cwd != NSHomeDirectory() { c.title = (c.cwd as NSString).lastPathComponent }
        conversations.append(c)
        observe(c)
        select(c.id)
        saveSoon()
        return c
    }

    private var lastFolder: String? { nil }

    func select(_ id: String) {
        selectedId = id
        trilha = false
        Notifier.shared.clear(id)
        if let c = selected {
            c.unread = false
            if c.state == .done { c.state = .idle }
        }
    }

    func delete(_ c: Conversation) {
        c.stop()
        conversations.removeAll { $0.id == c.id }
        sinks[c.id] = nil
        if selectedId == c.id { selectedId = sorted.first?.id }
        saveSoon()
    }

    // MARK: concluir (arrastar pra esquerda) com desfazer

    @Published var undoConv: Conversation?
    private var undoWork: DispatchWorkItem?

    func conclude(_ c: Conversation) {
        Professor.shared.resumir(c)
        delete(c)
        undoConv = c
        undoWork?.cancel()
        let w = DispatchWorkItem { MainActor.assumeIsolated { ChatStore.shared.undoConv = nil } }
        undoWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w)
    }

    func undoConclude() {
        guard let c = undoConv else { return }
        undoWork?.cancel(); undoConv = nil
        if !conversations.contains(where: { $0.id == c.id }) {
            c.state = .idle
            conversations.append(c)
            observe(c)
        }
        select(c.id)
        saveSoon()
    }

    func stopAll() { conversations.forEach { $0.stop() } }

    private func observe(_ c: Conversation) {
        // repassa mudanças da conversa pra lista (ordem, prévia, status)
        sinks[c.id] = c.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    func saveSoon() {
        saveWork?.cancel()
        let w = DispatchWorkItem { MainActor.assumeIsolated { ChatStore.shared.saveNow() } }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
    }

    func saveNow() {
        let snaps = conversations.filter { !$0.items.isEmpty || $0.sessionId != nil || $0.id == selectedId }.map(\.snapshot)
        if let d = try? JSONEncoder().encode(snaps) { try? d.write(to: Self.file, options: .atomic) }
    }
}

extension String {
    var oneLine: String {
        let s = replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return s.count > 140 ? String(s.prefix(140)) + "…" : s
    }
}


// MARK: - nome automático

enum Titler {
    /// nomes de clientes/projetos tirados do índice da memória do Claude
    static let known: String = {
        let proj = NSHomeDirectory().replacingOccurrences(of: "/", with: "-")
        let f = NSHomeDirectory() + "/.claude/projects/\(proj)/memory/MEMORY.md"
        guard let s = try? String(contentsOfFile: f, encoding: .utf8) else { return "" }
        var names: [String] = []
        for line in s.split(separator: "\n") where line.hasPrefix("- [") {
            guard let end = line.firstIndex(of: "]") else { continue }
            let t = line[line.index(line.startIndex, offsetBy: 3)..<end]
            if t.lowercased().contains("feedback") || t.contains(":") { continue }
            names.append(String(t))
        }
        return names.prefix(60).joined(separator: "; ") + team
    }()

    /// equipe opcional, lida de ~/Library/Application Support/Bento/equipe.txt (fora do código)
    static let team: String = {
        let f = NSHomeDirectory() + "/Library/Application Support/Bento/equipe.txt"
        let t = ((try? String(contentsOfFile: f, encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "" : "; equipe: " + t
    }()

    static func run(_ prompt: String, done: @escaping @MainActor (String?) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: ClaudeEnv.shared.claudePath)
        p.arguments = ["-p", "--model", "haiku", "--tools", "", "--strict-mcp-config",
                       "--setting-sources", "", "--no-session-persistence"]
        p.currentDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        var e = ProcessInfo.processInfo.environment
        e["PATH"] = ClaudeEnv.shared.path
        e["BENTO_TITLE"] = "1"
        e.removeValue(forKey: "DASHI_TAB")
        p.environment = e
        let inP = Pipe(), outP = Pipe()
        p.standardInput = inP; p.standardOutput = outP; p.standardError = Pipe()
        p.terminationHandler = { _ in
            let d = outP.fileHandleForReading.readDataToEndOfFile()
            var t = (String(data: d, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            t = t.split(separator: "\n").first.map(String.init) ?? ""
            t = t.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”*. "))
            let ok = !t.isEmpty && t.count <= 60 && !t.lowercased().contains("not logged")
            DispatchQueue.main.async { MainActor.assumeIsolated { done(ok ? t : nil) } }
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
