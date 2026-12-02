import AppKit
import SwiftTerm

/// Window whose corner radius follows Prefs (overrides AppKit's private
/// -_cornerRadius, same trick Enderminal uses).
final class DashiWindow: NSWindow {
    @objc func _cornerRadius() -> CGFloat {
        MainActor.assumeIsolated { Prefs.shared.effectiveCorner }
    }
}

@MainActor
enum Appearance {
    /// Reads the system radius once, before any override is installed.
    static func captureSystemCorner() {
        let w = NSWindow(contentRect: .init(x: 0, y: 0, width: 100, height: 100),
                         styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        let sel = Selector(("_cornerRadius"))
        guard w.responds(to: sel), let m = class_getInstanceMethod(NSWindow.self, sel) else { return }
        typealias F = @convention(c) (AnyObject, Selector) -> CGFloat
        let r = unsafeBitCast(method_getImplementation(m), to: F.self)(w, sel)
        if r > 0 { Prefs.systemCornerRadius = r }
    }

    static func applyAppMode() {
        if let f = Prefs.shared.darkMode {
            NSApp.appearance = NSAppearance(named: f ? .darkAqua : .aqua); return
        }
        if let f = Prefs.shared.theme.fixedDark {
            NSApp.appearance = NSAppearance(named: f ? .darkAqua : .aqua); return
        }
        switch Prefs.shared.mode {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static func apply(to t: LocalProcessTerminalView) {
        let p = Prefs.shared, pal = p.palette
        t.font = p.font()
        t.installColors(pal.ansi.map { c in
            Color(red8: UInt16((c >> 16) & 0xff), green8: UInt16((c >> 8) & 0xff), blue8: UInt16(c & 0xff))
        })
        t.nativeForegroundColor = pal.fg
        t.nativeBackgroundColor = pal.bg
        // The container paints the background (so padding + titlebar match);
        // the terminal itself stays clear.
        t.backgroundOpacity = 0
        t.caretColor = pal.cursor
        t.selectedTextBackgroundColor = pal.selection
        t.optionAsMetaKey = p.optionAsMeta
        // DECSCUSR: 1/2 block, 3/4 underline, 5/6 bar (odd = blinking).
        let base = p.cursor == .block ? 1 : p.cursor == .underline ? 3 : 5
        t.feed(text: "\u{1b}[\(base + (p.cursorBlink ? 0 : 1)) q")
    }
}
