import AppKit

/// Sons 8-bit de tarefa concluída (sintetizados em tools/sons8bit.py).
@MainActor
enum Sounds {
    static let retro: [(id: String, label: String)] = [
        ("levelup", "Level up"), ("xp", "XP"), ("pling", "Bloco de nota"), ("bau", "Baú"),
    ]
    /// Fofos (tools/sons_fofos.py).
    static let fofos: [(id: String, label: String)] = [
        ("bolha", "Bolha"), ("miau", "Miau"), ("caixinha", "Caixinha"), ("kalimba", "Kalimba"),
        ("passarinho", "Passarinho"), ("pop", "Pop"), ("sininho", "Sininho"), ("yay", "Yay"),
    ]
    /// Enquanto existir, o hook Stop do Claude não toca o bip-bop dentro do app (evita som duplo).
    static let hookFlag = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Caches/dashi/som-8bit")
    private static var current: NSSound?

    static func play(_ name: String? = nil) {
        let p = Prefs.shared
        guard let url = Bundle.main.url(forResource: name ?? p.finishSoundName, withExtension: "wav", subdirectory: "Sounds")
                ?? Bundle.main.url(forResource: name ?? p.finishSoundName, withExtension: "wav") else { return }
        current?.stop()
        current = NSSound(contentsOf: url, byReference: true)
        current?.volume = Float(p.soundVolume)
        current?.play()
    }

    /// Sons de conversa (enviar / receber). Player próprio pra não cortar o som de concluído.
    private static var msgPlayer: NSSound?
    private static var lastReceive = Date.distantPast

    static func message(_ name: String) {
        let p = Prefs.shared
        guard p.messageSounds,
              let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds") else { return }
        if name == "receber" {
            guard Date().timeIntervalSince(lastReceive) > 1.5 else { return }
            lastReceive = Date()
        }
        msgPlayer?.stop()
        msgPlayer = NSSound(contentsOf: url, byReference: true)
        msgPlayer?.volume = Float(p.soundVolume * 0.8)
        msgPlayer?.play()
    }

    static func syncHookFlag() {
        if Prefs.shared.finishSound {
            FileManager.default.createFile(atPath: hookFlag.path, contents: Data())
        } else {
            try? FileManager.default.removeItem(at: hookFlag)
        }
    }
}
