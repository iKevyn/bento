import AppKit
import SwiftUI

/// Janela principal do Bento: as conversas, estilo app de mensagens.
@MainActor
final class ChatWindow: NSWindowController, NSWindowDelegate {
    static let shared = ChatWindow()

    private init() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.title = "Bento"
        win.tabbingMode = .disallowed
        win.minSize = NSSize(width: 760, height: 480)
        win.isReleasedWhenClosed = false
        win.isMovableByWindowBackground = false
        win.contentView = NSHostingView(rootView: ChatRoot())
        super.init(window: win)
        win.delegate = self
        if !win.setFrameUsingName("BentoChat") { win.center() }
        win.setFrameAutosaveName("BentoChat")
    }

    required init?(coder: NSCoder) { fatalError() }

    static func show() {
        let w = shared.window!
        shared.showWindow(nil)
        w.makeKeyAndOrderFront(nil)
        if ChatStore.shared.conversations.isEmpty { ChatStore.shared.newConversation() }
    }

    static var isKey: Bool { shared.window?.isKeyWindow == true }

    func windowDidBecomeKey(_ notification: Notification) {
        if let c = ChatStore.shared.selected {
            Notifier.shared.clear(c.id)
            c.unread = false
            if c.state == .done { c.state = .idle }
        }
    }
}
