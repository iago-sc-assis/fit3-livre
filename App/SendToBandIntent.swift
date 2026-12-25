import AppIntents
import Fit3Kit

/// Which app icon/category the band should use for a Shortcuts-forwarded notification.
enum BandAppKind: String, AppEnum {
    case messages, mail, phone, other, whatsapp, telegram, instagram

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Band App"
    static var caseDisplayRepresentations: [BandAppKind: DisplayRepresentation] = [
        .messages: "Messages",
        .mail: "Mail",
        .phone: "Phone",
        .other: "Outro",
        .whatsapp: "WhatsApp",
        .telegram: "Telegram",
        .instagram: "Instagram",
    ]

    var forwardedApp: ForwardedApp {
        switch self {
        case .messages: return .messages
        case .mail: return .mail
        case .phone: return .phone
        case .other: return .other
        case .whatsapp: return .whatsapp
        case .telegram: return .telegram
        case .instagram: return .instagram
        }
    }
}

/// Shortcuts action: "Enviar à Fit3 Livre". Used by personal automations such as
/// "When I get a message from anyone → Send <Sender> <Message> to band".
struct SendToBandIntent: AppIntent {
    static var title: LocalizedStringResource = "Enviar à Fit3 Livre"
    static var description = IntentDescription("Encaminha o título e texto da notificação à Galaxy Fit3.")
    static var openAppWhenRun = false

    @Parameter(title: "Título")
    var title: String

    @Parameter(title: "Mensagem", default: "")
    var message: String

    @Parameter(title: "App", default: .whatsapp)
    var app: BandAppKind

    static var parameterSummary: some ParameterSummary {
        Summary("Enviar \(\.$title) e \(\.$message) como \(\.$app)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let notification = OutgoingNotification(app: app.forwardedApp,
                                                title: title.isEmpty ? app.forwardedApp.displayName : title,
                                                body: message)
        Logbook.shared.add("Shortcut: \(app.rawValue)")
        let result = await BandManager.shared.deliver(notification)
        return .result(value: result)
    }
}

struct Fit3BridgeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SendToBandIntent(),
                    phrases: ["Enviar para a pulseira com \(.applicationName)"],
                    shortTitle: "Enviar à Fit3",
                    systemImageName: "applewatch.radiowaves.left.and.right")
    }
}
