import ServiceManagement
import UserNotifications
import SwiftUI

@main
struct OrbitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = OrbitModel()
    @AppStorage("list") private var list: SmartList = .inbox
    @AppStorage("layout") private var layout: ViewMode = .list

    /// A force-quit can save "no windows" as the restored state; a todo app should always open its window.
    init() {
        if CommandLine.arguments.contains("--dump-notifications") { NotificationDump.run() }
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true])
    }

    var body: some Scene {
        WindowGroup("Orbit") {
            ContentView()
                .environment(model)
                .background(TransparentWindow())
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1080, height: 700)
        .commands {
            CommandGroup(after: .appSettings) {
                LoginItemToggle()
            }
            CommandGroup(replacing: .newItem) {
                Button("New To-do") { NotificationCenter.default.post(name: .orbitFocusQuickAdd, object: nil) }
                    .keyboardShortcut("n")
            }
            CommandMenu("Go") {
                ForEach(Array(SmartList.allCases.enumerated()), id: \.element) { index, item in
                    Button(item.title) { list = item }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
                Divider()
                Button(layout == .list ? "Show as Cards" : "Show as List") { layout = layout == .list ? .cards : .list }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        LoginItem.enableOnFirstLaunch()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

extension Notification.Name {
    static let orbitFocusQuickAdd = Notification.Name("orbitFocusQuickAdd")
}

/// Clears the window background so the glass backdrop shows the desktop blur through it.
private struct TransparentWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.isOpaque = false
            window.backgroundColor = .clear
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// Orbit should run whenever the Mac is on; it registers as a login item once, and the menu toggle owns it after that.
enum LoginItem {
    private static let offeredKey = "loginItemOffered"

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func enableOnFirstLaunch() {
        guard Bundle.main.bundleIdentifier == "com.lsingh.orbit", !UserDefaults.standard.bool(forKey: offeredKey) else { return }
        UserDefaults.standard.set(true, forKey: offeredKey)
        set(true)
    }

    static func set(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Orbit login item \(enabled ? "register" : "unregister") failed: \(error.localizedDescription)")
        }
    }
}

private struct LoginItemToggle: View {
    @State private var enabled = LoginItem.isEnabled

    var body: some View {
        Toggle("Open at Login", isOn: $enabled)
            .onChange(of: enabled) { _, value in
                LoginItem.set(value)
                enabled = LoginItem.isEnabled
            }
            .onAppear { enabled = LoginItem.isEnabled }
    }
}

/// `Orbit --dump-notifications` prints what macOS holds for this bundle (scheduled + delivered) and exits.
enum NotificationDump {
    static func run() -> Never {
        let center = UNUserNotificationCenter.current()
        let done = DispatchSemaphore(value: 0)
        center.getNotificationSettings { settings in
            print("authorization \(settings.authorizationStatus.rawValue) alert \(settings.alertSetting.rawValue)")
        }
        center.getPendingNotificationRequests { pending in
            print("pending \(pending.count)")
            for request in pending { print("  \(request.identifier) | \(request.content.title) | \(request.content.body) | \(String(describing: request.trigger))") }
            center.getDeliveredNotifications { delivered in
                print("delivered \(delivered.count)")
                for note in delivered { print("  \(note.request.identifier) | \(note.request.content.title) | \(note.request.content.body) | \(note.date)") }
                done.signal()
            }
        }
        done.wait()
        exit(0)
    }
}
