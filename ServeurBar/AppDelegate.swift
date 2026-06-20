import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let profileStore = ProfileStore()
    let mountService = MountService()
    private var statusBarController: StatusBarController?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        mountService.startMonitoring { [weak self] in
            self?.profileStore.profiles ?? []
        }

        statusBarController = StatusBarController(
            profileStore: profileStore,
            mountService: mountService,
            openSettings: { [weak self] in
                self?.showSettings()
            }
        )

        FinderSidebarService.cleanupBrokenEntries()
        mountService.refreshStatus()
        registerSidebarForConnectedProfiles()
    }

    private func registerSidebarForConnectedProfiles() {
        for profile in profileStore.profiles where mountService.isConnected(profile) {
            guard let mount = SMBNetFSMounter.existingMount(for: profile) else { continue }
            FinderSidebarService.registerIfNeeded(
                profile: profile,
                mountURL: URL(fileURLWithPath: mount.mountPath)
            )
        }
    }

    func showSettings() {
        if let settingsWindow {
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hostingController = NSHostingController(
            rootView: SettingsView().environmentObject(profileStore)
        )

        let window = NSWindow(contentViewController: hostingController)
        window.title = "Réglages ServerMounter"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 500, height: 560))
        window.center()
        window.isReleasedWhenClosed = false
        settingsWindow = window

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
