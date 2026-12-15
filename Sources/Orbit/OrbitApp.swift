import ServiceManagement
import SwiftUI

@main
struct OrbitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = OrbitModel()

    /// A force-quit can save "no windows" as the restored state; a todo app should always open its window.
    init() {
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
