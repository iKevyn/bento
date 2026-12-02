import AppKit
import UserNotifications

/// Avisos do Bento: banner na Central de Notificações + Dock pulando.
/// Clicar no banner abre a conversa.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private let center = UNUserNotificationCenter.current()

    func setup() {
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func post(conv: Conversation, title: String, body: String) {
        if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
        guard Prefs.shared.notifyBanner else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        // o som de fim já toca pelo Bento quando ligado
        if !Prefs.shared.finishSound { content.sound = .default }
        content.threadIdentifier = conv.id
        content.userInfo = ["conv": conv.id]
        center.add(UNNotificationRequest(identifier: conv.id, content: content, trigger: nil))
    }

    /// cartão "o que tu aprendeu" depois de concluir uma conversa
    func postLicao(_ l: Licao) {
        guard Prefs.shared.notifyBanner else { return }
        let content = UNMutableNotificationContent()
        content.title = "Aprendeu: " + l.conceitos.map(\.nome).prefix(3).joined(separator: ", ")
        content.body = l.resumo
        content.userInfo = ["trilha": true]
        center.add(UNNotificationRequest(identifier: "licao-" + l.id, content: content, trigger: nil))
    }

    func clear(_ convId: String) {
        center.removeDeliveredNotifications(withIdentifiers: [convId])
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.content.userInfo["conv"] as? String
        let trilha = r.notification.request.content.userInfo["trilha"] as? Bool ?? false
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                NSApp.activate()
                ChatWindow.show()
                if let id { ChatStore.shared.select(id) }
                if trilha { ChatStore.shared.trilha = true }
            }
            done()
        }
    }
}
