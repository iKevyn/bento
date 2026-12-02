import SwiftUI

/// Ingredientes do bento em pixel: cada conversa nova ganha um como avatar.
struct Sushi: Identifiable, Hashable {
    let id: String
    let name: String
    let rows: [String]
    /// cor do app quando essa conversa está aberta (claro, escuro)
    var tint: (UInt32, UInt32) { Sushi.tints[id] ?? (0xc2412d, 0xe0604a) }

    static func == (a: Sushi, b: Sushi) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    static let tints: [String: (UInt32, UInt32)] = [
        "onigiri": (0xc2412d, 0xe0604a),   // laca do Bento
        "salmao": (0xdc6a3e, 0xf28c5e),    // salmão
        "maguro": (0xb8303c, 0xe85a64),    // atum
        "tamago": (0xb98512, 0xe8b440),    // ovo
        "ebi": (0xd4506a, 0xf27e92),       // camarão
        "maki": (0x3d6a4c, 0x7fb08e),      // alga
        "kappa": (0x4f8f34, 0x8cc86a),     // pepino
        "uramaki": (0x8a5a3a, 0xc8966a),   // gergelim
        "temaki": (0x2b7a74, 0x5ec2ba),    // shissô
        "sashimi": (0xe2557a, 0xff8fa8),   // rosa
        "gunkan": (0xe0621c, 0xff8a40),    // ikura
        "wasabi": (0x6a9a26, 0xa4d45c),    // wasabi
    ]

    // o contorno, w arroz, n alga, e olho, k bochecha, s/S salmão, t/T atum, y tamago,
    // p/P camarão, r/R ikura, g verde, d gergelim
    static let hexes: [Character: UInt32] = [
        "o": 0x2b1d17, "w": 0xfffaf2, "n": 0x2f4a35, "e": 0x2b1d17, "k": 0xf1a5a0,
        "s": 0xf0855a, "S": 0xf9b892, "t": 0xc8323a, "T": 0xe46a70, "y": 0xf5c842,
        "p": 0xf07a4a, "P": 0xfff0e4, "r": 0xff7a2e, "R": 0xffb46b, "g": 0x7fbf5a,
        "d": 0x2b1d17,
    ]

    static let colors: [Character: Color] = [
        "o": hex(0x2b1d17), "w": hex(0xfffaf2), "n": hex(0x2f4a35), "e": hex(0x2b1d17), "k": hex(0xf1a5a0),
        "s": hex(0xf0855a), "S": hex(0xf9b892), "t": hex(0xc8323a), "T": hex(0xe46a70), "y": hex(0xf5c842),
        "p": hex(0xf07a4a), "P": hex(0xfff0e4), "r": hex(0xff7a2e), "R": hex(0xffb46b), "g": hex(0x7fbf5a),
        "d": hex(0x2b1d17),
    ]

    static let all: [Sushi] = [
        Sushi(id: "onigiri", name: "Onigiri", rows: [
            ".....oo.....", "....owwo....", "...owwwwo...", "..owwwwwwo..", "..owewwewo..", ".owkwwwwkwo.",
            ".owwwwwwwwo.", "owwnnnnnnwwo", "ownnnnnnnnwo", "onnnnnnnnnno", ".oooooooooo."]),
        Sushi(id: "salmao", name: "Nigiri de salmão", rows: [
            "............", "..oooooooo..", ".osSssSssSo.", "osssSssSssso", "oSssSssSssSo", ".owwwwwwwwo.",
            "owwewwwwewwo", "owkwwwwwwkwo", "owwwwwwwwwwo", ".oooooooooo."]),
        Sushi(id: "maguro", name: "Maguro", rows: [
            "............", "..oooooooo..", ".otTttTttTo.", "otttTttTttto", "oTttTttTttTo", ".owwwwwwwwo.",
            "owwewwwwewwo", "owkwwwwwwkwo", "owwwwwwwwwwo", ".oooooooooo."]),
        Sushi(id: "tamago", name: "Tamago", rows: [
            "............", "..oooooooo..", ".oyyyyyyyyo.", "oyyyyyyyyyyo", "onnnnnnnnnno", "oyyyyyyyyyyo",
            ".owwwwwwwwo.", "owwewwwwewwo", "owkwwwwwwkwo", ".oooooooooo."]),
        Sushi(id: "ebi", name: "Ebi", rows: [
            "oo..........", "opoooooooo..", ".opPpPpPpPo.", ".oppPpPpPppo", "..oPpPpPpPo.", ".owwwwwwwwo.",
            "owwewwwwewwo", "owkwwwwwwkwo", "owwwwwwwwwwo", ".oooooooooo."]),
        Sushi(id: "maki", name: "Maki", rows: [
            "..oooooooo..", ".onwwwwwwno.", "onwwwsswwwno", "onwwssssswno", "onwwwsswwwno", "onnwwwwwwnno",
            "onnnnnnnnnno", "onnwnnnnwnno", "onknnnnnnkno", "onnnnnnnnnno", ".oooooooooo."]),
        Sushi(id: "kappa", name: "Kappamaki", rows: [
            "..oooooooo..", ".onwwwwwwno.", "onwwwggwwwno", "onwwggggwwno", "onwwwggwwwno", "onnwwwwwwnno",
            "onnnnnnnnnno", "onnwnnnnwnno", "onknnnnnnkno", "onnnnnnnnnno", ".oooooooooo."]),
        Sushi(id: "uramaki", name: "Uramaki", rows: [
            "..oooooooo..", ".owwdwwwdwo.", "owwnnnnnnwwo", "ownsssggsnwo", "owwnnnnnnwwo", "owdwwwdwwwdo",
            "owwewwwwewwo", "owkwwdwwwkwo", "owdwwwwwdwwo", ".oooooooooo."]),
        Sushi(id: "temaki", name: "Temaki", rows: [
            "oooooooooo..", "ogsSgwsSgo..", "owwwwwwwwno.", ".onnnnnnnno.", ".onwnnnnwno.", ".onknnnnkno.",
            "..onnnnnno..", "..onnnnno...", "...onnnno...", "....onno....", ".....oo....."]),
        Sushi(id: "sashimi", name: "Sashimi", rows: [
            "............", "...oooooooo.", "..osSsSsSsSo", ".osSsSsSsSso", "osSsSsSsSsso", "ossesssessso",
            "oskssssskso.", "osssssssso..", ".oooooooo..."]),
        Sushi(id: "gunkan", name: "Gunkan de ikura", rows: [
            "............", ".o.oo.oo.o..", "orRrrRrrRrro", "oRrrRrrRrrRo", "onnnnnnnnnno", "onnwnnnnwnno",
            "onknnnnnnkno", "onnnnnnnnnno", "onnnnnnnnnno", ".oooooooooo."]),
        Sushi(id: "wasabi", name: "Wasabi", rows: [
            "............", ".....oo.....", "....oggo....", "...oggggo...", "..oggggggo..", ".oggeggeggo.",
            ".ogkggggkgo.", "oggggggggggo", ".oooooooooo."]),
    ]

    static func byId(_ id: String) -> Sushi { all.first { $0.id == id } ?? all[0] }

    /// Prefere um ingrediente que ainda não está em uso.
    static func pick(excluding used: Set<String>) -> Sushi {
        let free = all.filter { !used.contains($0.id) }
        return (free.isEmpty ? all : free).randomElement()!
    }

    private static func hex(_ v: UInt32) -> Color {
        Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }
}

/// Desenha o sushi em pixels; quando `animating`, dá pulinhos e pisca.
struct SushiView: View {
    let sushi: Sushi
    var animating = false
    /// pulos grandes (terminou / chamando você)
    var hopping = false

    var body: some View {
        if animating || hopping {
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { ctx in
                canvas(t: ctx.date.timeIntervalSinceReferenceDate)
            }
        } else {
            canvas(t: nil)
        }
    }

    private func canvas(t: Double?) -> some View {
        Canvas { g, size in
            let rows = sushi.rows.map { Array($0) }
            let w = rows.map(\.count).max() ?? 12, h = rows.count
            let px = min(size.width / CGFloat(w), size.height / CGFloat(max(h, 11)))
            var bob: CGFloat = 0, blink = false
            if let t, hopping && !animating {
                // pula, cai, descansa um pouco
                let cyc = t.truncatingRemainder(dividingBy: 1.1)
                if cyc < 0.45 { bob = sin(cyc / 0.45 * .pi) * px * 3.2 }
                blink = t.truncatingRemainder(dividingBy: 2.8) > 2.62
            } else if let t {
                let phase = t * 2 * .pi / 0.9
                bob = (max(0, sin(phase)) * 2).rounded() * px * 0.7
                blink = t.truncatingRemainder(dividingBy: 2.8) > 2.62
            }
            let ox = (size.width - CGFloat(w) * px) / 2
            let oy = (size.height - CGFloat(h) * px) / 2 - bob
            for (r, row) in rows.enumerated() {
                for (c, ch) in row.enumerated() {
                    var key = ch
                    if blink && ch == "e" { key = "w" }
                    guard let col = Sushi.colors[key] else { continue }
                    g.fill(Path(CGRect(x: ox + CGFloat(c) * px, y: oy + CGFloat(r) * px, width: px + 0.3, height: px + 0.3)), with: .color(col))
                }
            }
        }
    }
}
