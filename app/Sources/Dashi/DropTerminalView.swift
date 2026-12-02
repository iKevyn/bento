import AppKit
import SwiftTerm

/// Terminal that accepts drag and drop like Terminal.app: dropped files become
/// shell-escaped paths. Images without a file (dragged from a browser) are
/// saved to a temp PNG first, so Claude Code can attach them.
final class DropTerminalView: LocalProcessTerminalView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .URL, .png, .tiff, .string])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        var parts: [String] = []
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            parts = urls.map { Self.escape($0.path) }
        } else if let img = NSImage(pasteboard: pb), let path = Self.saveTemp(img) {
            parts = [Self.escape(path)]
        } else if let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty {
            parts = urls.map { $0.absoluteString }
        } else if let s = pb.string(forType: .string) {
            parts = [s]
        }
        guard !parts.isEmpty else { return false }
        let text = parts.joined(separator: " ") + " "
        // Go through SwiftTerm's own paste (bracketed paste when the app asks
        // for it), then put the user's clipboard back.
        let general = NSPasteboard.general
        let saved = (general.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        }
        general.clearContents()
        general.setString(text, forType: .string)
        paste(self)
        general.clearContents()
        if !saved.isEmpty { general.writeObjects(saved) }
        window?.makeFirstResponder(self)
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    static func escape(_ p: String) -> String {
        var out = ""
        for c in p {
            if " \\'\"()[]{}&;|<>*?$`!#~".contains(c) { out.append("\\") }
            out.append(c)
        }
        return out
    }

    static func saveTemp(_ img: NSImage) -> String? {
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dashi-drops", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = dir.appendingPathComponent("imagem-\(Int(Date().timeIntervalSince1970 * 1000)).png")
        do { try png.write(to: f); return f.path } catch { return nil }
    }
}
