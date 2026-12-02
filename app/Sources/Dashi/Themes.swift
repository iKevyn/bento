import AppKit

struct Palette {
    let bg: NSColor, fg: NSColor, cursor: NSColor, selection: NSColor
    let ansi: [UInt32]
}

struct Theme: Identifiable {
    let id: String
    let name: String
    let light: Palette
    let dark: Palette
    /// true = sempre escuro, false = sempre claro, nil = segue o modo.
    var fixedDark: Bool? = nil
    /// fixedDark é aplicado em Prefs.isDark(); aqui a escolha é só o modo recebido.
    func palette(dark isDark: Bool) -> Palette { isDark ? dark : light }
}

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
             blue: CGFloat(v & 0xff) / 255, alpha: a)
}

enum Themes {
    static let basicANSI: [UInt32] = [
        0x000000, 0xc23621, 0x25bc24, 0xadad27, 0x492ee1, 0xd338d3, 0x33bbc8, 0xcbcccd,
        0x818383, 0xfc391f, 0x31e722, 0xeaec23, 0x5833ff, 0xf935f8, 0x14f0f0, 0xe9ebeb,
    ]

    // Claros (vindos do Enderminal): arroz + salmão, e grama de dia.
    static let sushi = Palette(bg: hex(0xfff8f4), fg: hex(0x2b1d20), cursor: hex(0xe2557a), selection: hex(0xe2557a, 0.20),
        ansi: [0x2b1d20, 0xc8324a, 0x3e7a4c, 0xa8670a, 0x3d6aa8, 0xc93f7a, 0x2b8585, 0x7a6a6e,
               0x9c8a8f, 0xe2557a, 0x4f9a62, 0xc98516, 0x5287cc, 0xe2659a, 0x36a3a3, 0xb8a8ac])
    static let creeperClaro = Palette(bg: hex(0xf5f8f1), fg: hex(0x1f2a1c), cursor: hex(0x3e9b35), selection: hex(0x5ebe50, 0.25),
        ansi: [0x1f2a1c, 0xc13b2e, 0x2f7d27, 0x9a6a00, 0x2f63a8, 0x8d3fa3, 0x1f8476, 0x6e7a69,
               0x8a9785, 0xe0503f, 0x43a838, 0xb88300, 0x3d7cc9, 0xa855c2, 0x28a08f, 0xb4bfae])

    // Versões escuras dos temas claros, usadas pelo toggle ☀︎/☾.
    static let sushiDark = Palette(bg: hex(0x1c1517), fg: hex(0xf6e9e6), cursor: hex(0xff8fa8), selection: hex(0xe2557a, 0.30),
        ansi: [0xf6e9e6, 0xff6b7d, 0x86c98e, 0xe8b45c, 0x7aa6e8, 0xf08ab8, 0x6fc4c4, 0xcbb9b6,
               0x8a7578, 0xff8b9a, 0xa4dda9, 0xf5cf8c, 0x9cc2f5, 0xf7a9d0, 0x8fd8d8, 0xffffff])
    static let creeperDark = Palette(bg: hex(0x0f140e), fg: hex(0xdfeed8), cursor: hex(0x7bd96b), selection: hex(0x5ec24f, 0.28),
        ansi: [0x171f15, 0xff5a4a, 0x7bd96b, 0xe8c860, 0x6fa8ff, 0xc57cff, 0x5fd6c0, 0xcfdcc9,
               0x3f4f3a, 0xff7d70, 0xa2ec93, 0xf5dc8a, 0x9cc4ff, 0xd9a3ff, 0x8fe8d6, 0xffffff])

    // Bento: arroz + laca vermelha; à noite, caixa de laca escura.
    static let bentoLight = Palette(bg: hex(0xfffaf2), fg: hex(0x2b1d17), cursor: hex(0xc2412d), selection: hex(0xc2412d, 0.18),
        ansi: [0x2b1d17, 0xc2412d, 0x4f7a3f, 0xa8670a, 0x3d6aa8, 0xb84a78, 0x2b8585, 0x7a6a62,
               0x9c8a80, 0xd9553f, 0x5f9a4c, 0xc98516, 0x5287cc, 0xd0628f, 0x36a3a3, 0xb8a89c])
    static let bentoDark = Palette(bg: hex(0x1d1512), fg: hex(0xf3e6d8), cursor: hex(0xe0614a), selection: hex(0xc2412d, 0.32),
        ansi: [0x3a2a24, 0xf07a62, 0x9cc48a, 0xe8b45c, 0x7aa6e8, 0xe89ab8, 0x6fc4c4, 0xd8c8b8,
               0x6a5248, 0xff9580, 0xb4dba2, 0xf5cf8c, 0x9cc2f5, 0xf5b5cf, 0x8fd8d8, 0xfffaf2])

    static let all: [Theme] = [
        Theme(id: "bento", name: "Bento", light: bentoLight, dark: bentoDark),
        Theme(id: "basic", name: "Terminal",
              light: Palette(bg: .white, fg: .black, cursor: hex(0x929292), selection: hex(0xb3d7ff), ansi: basicANSI),
              dark: Palette(bg: hex(0x1e1e1e), fg: hex(0xe6e6e6), cursor: hex(0x999999), selection: hex(0x3f5c8c), ansi: basicANSI)),
        Theme(id: "pro", name: "Pro",
              light: Palette(bg: .black, fg: hex(0xf2f2f2), cursor: hex(0x4d4d4d), selection: hex(0x414141), ansi: basicANSI),
              dark: Palette(bg: .black, fg: hex(0xf2f2f2), cursor: hex(0x4d4d4d), selection: hex(0x414141), ansi: basicANSI)),
        Theme(id: "ender", name: "Ender",
              light: Palette(bg: hex(0xfffafa), fg: hex(0x2a1f22), cursor: hex(0xef6f8f), selection: hex(0xef6f8f, 0.22),
                             ansi: [0x2a1f22, 0xc9302c, 0x3f7d4f, 0xa8670a, 0x3d6fb0, 0xc93f7a, 0x2b8a8a, 0x7a6a6e,
                                    0x9c8a8f, 0xe2557a, 0x4f9a62, 0xc98516, 0x5287cc, 0xe2659a, 0x36a3a3, 0xb8a8ac]),
              dark: Palette(bg: hex(0x0a090d), fg: hex(0xe9e2f5), cursor: hex(0xe079fa), selection: hex(0xc45cff, 0.28),
                            ansi: [0x16131c, 0xff4f7a, 0x7ee0b4, 0xf2c97d, 0x9b6bff, 0xd65cff, 0x8fb8ff, 0xd9d0e8,
                                   0x4a3f5c, 0xff7a9b, 0xa3f0cd, 0xffdca0, 0xb894ff, 0xe98bff, 0xb3d0ff, 0xffffff]),
              fixedDark: true),
        Theme(id: "creeper", name: "Creeper",
              light: Palette(bg: hex(0xf5f8f1), fg: hex(0x1f2a1c), cursor: hex(0x3e9b35), selection: hex(0x5ebe50, 0.25),
                             ansi: [0x1f2a1c, 0xc13b2e, 0x2f7d27, 0x9a6a00, 0x2f63a8, 0x8d3fa3, 0x1f8476, 0x6e7a69,
                                    0x8a9785, 0xe0503f, 0x43a838, 0xb88300, 0x3d7cc9, 0xa855c2, 0x28a08f, 0xb4bfae]),
              dark: Palette(bg: hex(0x0f140e), fg: hex(0xdfeed8), cursor: hex(0x7bd96b), selection: hex(0x5ec24f, 0.28),
                            ansi: [0x171f15, 0xff5a4a, 0x7bd96b, 0xe8c860, 0x6fa8ff, 0xc57cff, 0x5fd6c0, 0xcfdcc9,
                                   0x3f4f3a, 0xff7d70, 0xa2ec93, 0xf5dc8a, 0x9cc4ff, 0xd9a3ff, 0x8fe8d6, 0xffffff]),
              fixedDark: true),
        Theme(id: "sushi", name: "Sushi",
              light: sushi, dark: sushiDark, fixedDark: false),
        Theme(id: "creeper-claro", name: "Creeper Claro",
              light: creeperClaro, dark: creeperDark, fixedDark: false),
        Theme(id: "noite", name: "Noite",
              light: Palette(bg: hex(0xeef1f6), fg: hex(0x2e3440), cursor: hex(0x5e81ac), selection: hex(0x88c0d0, 0.35),
                             ansi: [0x3b4252, 0xbf616a, 0x5f8a4f, 0xb08a3e, 0x5e81ac, 0x9a6a96, 0x4c8f9c, 0x7b8394,
                                    0x4c566a, 0xd0707a, 0x6f9a5f, 0xc09a4e, 0x6e91bc, 0xaa7aa6, 0x5c9fac, 0x9ba3b4]),
              dark: Palette(bg: hex(0x15171c), fg: hex(0xd8dee9), cursor: hex(0x88c0d0), selection: hex(0x4c566a, 0.6),
                            ansi: [0x3b4252, 0xbf616a, 0xa3be8c, 0xebcb8b, 0x81a1c1, 0xb48ead, 0x88c0d0, 0xe5e9f0,
                                   0x4c566a, 0xd08770, 0xb4d39c, 0xf0d399, 0x8fbcbb, 0xc895bf, 0x93ccdc, 0xeceff4])),
    ]

    static func byId(_ id: String) -> Theme { all.first { $0.id == id } ?? all[0] }
}
