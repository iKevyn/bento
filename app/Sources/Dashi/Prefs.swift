import AppKit
import Combine

enum Backdrop: String, CaseIterable, Identifiable { case solid, glass, frosted
    var id: String { rawValue }
    var label: String { switch self { case .solid: "Sólido"; case .glass: "Vidro líquido"; case .frosted: "Fosco" } }
}
enum CursorShape: String, CaseIterable, Identifiable { case block, bar, underline
    var id: String { rawValue }
    var label: String { switch self { case .block: "Bloco"; case .bar: "Barra"; case .underline: "Sublinhado" } }
}
enum Mode: String, CaseIterable, Identifiable { case system, light, dark
    var id: String { rawValue }
    var label: String { switch self { case .system: "Sistema"; case .light: "Claro"; case .dark: "Escuro" } }
}

/// All user settings, saved in UserDefaults and applied live.
@MainActor
final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let d = UserDefaults.standard
    static var systemCornerRadius: CGFloat = 16

    @Published var fontFamily: String { didSet { d.set(fontFamily, forKey: "fontFamily") } }
    @Published var fontSize: Double { didSet { d.set(fontSize, forKey: "fontSize") } }
    @Published var themeId: String { didSet { d.set(themeId, forKey: "themeId") } }
    @Published var mode: Mode { didSet { d.set(mode.rawValue, forKey: "mode") } }
    /// nil = segue tema/modo; true/false = forçado pelo toggle ☀︎/☾.
    @Published var darkMode: Bool? { didSet {
        if let v = darkMode { d.set(v, forKey: "darkMode") } else { d.removeObject(forKey: "darkMode") }
    } }
    @Published var opacity: Double { didSet { d.set(opacity, forKey: "opacity") } }
    @Published var backdrop: Backdrop { didSet { d.set(backdrop.rawValue, forKey: "backdrop") } }
    /// nil = system default.
    @Published var cornerRadius: Double? { didSet { d.set(cornerRadius ?? -1, forKey: "cornerRadius") } }
    @Published var padding: Double { didSet { d.set(padding, forKey: "padding") } }
    @Published var cursor: CursorShape { didSet { d.set(cursor.rawValue, forKey: "cursor") } }
    @Published var cursorBlink: Bool { didSet { d.set(cursorBlink, forKey: "cursorBlink") } }
    @Published var optionAsMeta: Bool { didSet { d.set(optionAsMeta, forKey: "optionAsMeta") } }
    /// Abre o Claude com --dangerously-skip-permissions.
    @Published var skipPermissions: Bool { didSet { d.set(skipPermissions, forKey: "skipPermissions") } }
    /// Liga o Claude in Chrome (--chrome) nas conversas e abas.
    @Published var chrome: Bool { didSet { d.set(chrome, forKey: "chrome") } }
    @Published var finishSound: Bool { didSet { d.set(finishSound, forKey: "finishSound"); Sounds.syncHookFlag() } }
    @Published var notifyBanner: Bool { didSet { d.set(notifyBanner, forKey: "notifyBanner") } }
    @Published var finishSoundName: String { didSet { d.set(finishSoundName, forKey: "finishSoundName") } }
    @Published var messageSounds: Bool { didSet { d.set(messageSounds, forKey: "messageSounds") } }
    @Published var soundVolume: Double { didSet { d.set(soundVolume, forKey: "soundVolume") } }
    /// Zoom do chat (⌘+ / ⌘- / ⌘0 com a janela de conversas na frente).
    @Published var chatZoom: Double { didSet { d.set(chatZoom, forKey: "chatZoom") } }

    private init() {
        d.register(defaults: ["fontFamily": "SF Mono", "fontSize": 12.0, "themeId": "bento", "mode": "system",
                              "opacity": 1.0, "backdrop": "solid", "cornerRadius": -1.0, "padding": 6.0,
                              "cursor": "block", "cursorBlink": false, "optionAsMeta": false, "skipPermissions": true, "chrome": true,
                              "finishSound": false, "notifyBanner": true, "finishSoundName": "levelup", "soundVolume": 0.5, "messageSounds": true, "chatZoom": 1.0])
        fontFamily = d.string(forKey: "fontFamily")!
        fontSize = d.double(forKey: "fontSize")
        themeId = d.string(forKey: "themeId")!
        mode = Mode(rawValue: d.string(forKey: "mode")!) ?? .system
        darkMode = d.object(forKey: "darkMode") as? Bool
        opacity = d.double(forKey: "opacity")
        backdrop = Backdrop(rawValue: d.string(forKey: "backdrop")!) ?? .solid
        let r = d.double(forKey: "cornerRadius"); cornerRadius = r < 0 ? nil : r
        padding = d.double(forKey: "padding")
        cursor = CursorShape(rawValue: d.string(forKey: "cursor")!) ?? .block
        cursorBlink = d.bool(forKey: "cursorBlink")
        optionAsMeta = d.bool(forKey: "optionAsMeta")
        skipPermissions = d.bool(forKey: "skipPermissions")
        chrome = d.bool(forKey: "chrome")
        finishSound = d.bool(forKey: "finishSound")
        notifyBanner = d.bool(forKey: "notifyBanner")
        finishSoundName = d.string(forKey: "finishSoundName")!
        soundVolume = d.double(forKey: "soundVolume")
        messageSounds = d.bool(forKey: "messageSounds")
        chatZoom = d.double(forKey: "chatZoom")
    }

    var effectiveCorner: CGFloat { cornerRadius.map { CGFloat($0) } ?? Self.systemCornerRadius }
    var theme: Theme { Themes.byId(themeId) }

    func isDark() -> Bool {
        if let f = darkMode { return f }
        if let f = theme.fixedDark { return f }
        switch mode {
        case .light: return false
        case .dark: return true
        case .system: return NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
    }
    var palette: Palette { theme.palette(dark: isDark()) }

    func font(size: CGFloat? = nil) -> NSFont {
        let s = size ?? CGFloat(fontSize)
        if fontFamily == "SF Mono" { return .monospacedSystemFont(ofSize: s, weight: .regular) }
        return NSFontManager.shared.font(withFamily: fontFamily, traits: [], weight: 5, size: s)
            ?? .monospacedSystemFont(ofSize: s, weight: .regular)
    }

    /// Bundled pixel fonts first, then every installed monospaced family.
    static let fontChoices: [String] = {
        let featured = ["SF Mono", "Departure Mono", "Monocraft", "JetBrains Mono", "Menlo"]
        let fm = NSFontManager.shared
        let mono = fm.availableFontFamilies.filter { fam in
            guard !featured.contains(fam), !fam.hasPrefix("."),
                  let f = fm.font(withFamily: fam, traits: [], weight: 5, size: 12) else { return false }
            return f.isFixedPitch
        }.sorted()
        return featured.filter { $0 == "SF Mono" || fm.availableFontFamilies.contains($0) } + mono
    }()
}
