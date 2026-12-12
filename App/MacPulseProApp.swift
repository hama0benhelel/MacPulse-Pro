import AppKit
import Combine
import SwiftUI

@main
struct MacPulseProApp: App {
    @NSApplicationDelegateAdaptor(AppController.self) private var controller

    var body: some Scene {
        MenuBarExtra {
            MenuDashboard(controller: controller, model: controller.model, preferences: controller.preferences)
        } label: {
            MenuLabel(model: controller.model, preferences: controller.preferences)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(preferences: controller.preferences, alerts: controller.model.alerts)
        }
    }
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = MonitorModel()
    let preferences = Preferences()
    private var panel: NSPanel?
    private var settingsObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start(settings: preferences)
        showPanel()
        settingsObserver = preferences.objectWillChange.sink { [weak self] in
            Task { @MainActor [weak self] in self?.applyPreferences() }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(WidgetSnapshotStore.dashboardURL) { showPanel() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func togglePanel() {
        if panel?.isVisible == true {
            panel?.orderOut(nil)
            model.setPanelVisible(false, settings: preferences)
        } else {
            showPanel()
        }
    }

    func showPanel() {
        if panel == nil {
            let window = NSPanel(contentRect: .init(x: 0, y: 0, width: 365, height: 405),
                                 styleMask: [.titled, .closable, .fullSizeContentView, .resizable],
                                 backing: .buffered, defer: false)
            window.title = "MacPulse Pro"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.hidesOnDeactivate = false
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            let hosting = NSHostingView(rootView: DashboardView(model: model, preferences: preferences))
            hosting.sizingOptions = []
            window.contentView = hosting
            window.contentMinSize = .init(width: 340, height: 335)
            window.center()
            window.setFrameAutosaveName("MacPulsePanel")
            window.setFrameUsingName("MacPulsePanel")
            panel = window
            applyPreferences()
        }
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
        updatePanelVisibility()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        updatePanelVisibility()
    }

    func windowWillClose(_ notification: Notification) {
        model.setPanelVisible(false, settings: preferences)
    }

    private func updatePanelVisibility() {
        let visible = panel?.isVisible == true && panel?.occlusionState.contains(.visible) == true
        model.setPanelVisible(visible, settings: preferences)
    }

    private func applyPreferences() {
        panel?.level = preferences.alwaysOnTop ? .floating : .normal
        panel?.alphaValue = preferences.opacity
        let appearance: NSAppearance.Name? = switch preferences.theme {
        case .system: nil
        case .light: .aqua
        case .dark: .darkAqua
        }
        NSApp.appearance = appearance.flatMap(NSAppearance.init(named:))
    }

    func openActivityMonitor() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init(), completionHandler: nil)
        }
    }
}
