import AppKit
import Foundation

@MainActor
final class MountService: ObservableObject {
    @Published private(set) var connectedIDs: Set<UUID> = []

    private var timer: Timer?
    private var profilesProvider: (() -> [ServerProfile])?
    private var mountingIDs = Set<UUID>()
    private var knownMountPaths: [String: String] = [:]

    private let knownMountsKey = "knownMountPathsByProfile"

    var hasAnyConnection: Bool {
        !connectedIDs.isEmpty
    }

    func isConnected(_ profile: ServerProfile) -> Bool {
        connectedIDs.contains(profile.id)
    }

    init() {
        knownMountPaths = UserDefaults.standard.dictionary(forKey: knownMountsKey) as? [String: String] ?? [:]
    }

    func startMonitoring(profilesProvider: @escaping () -> [ServerProfile]) {
        self.profilesProvider = profilesProvider

        timer?.invalidate()
        let newTimer = Timer(timeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshStatus()
            }
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer

        refreshStatus()
    }

    func refreshStatus() {
        guard let profilesProvider else { return }
        updateConnectionStatus(profiles: profilesProvider())
    }

    func updateConnectionStatus(profiles: [ServerProfile]) {
        var connected = Set<UUID>()

        for profile in profiles {
            if let url = SMBNetFSMounter.isVolumeMounted(for: profile) {
                connected.insert(profile.id)
                rememberMount(profileID: profile.id, path: url.path)
                continue
            }

            if let storedPath = knownMountPaths[profile.id.uuidString],
               SMBNetFSMounter.isMountedAtPath(storedPath) {
                connected.insert(profile.id)
            }
        }

        connectedIDs = connected
        persistKnownMounts()
    }

    func mount(profile: ServerProfile) {
        guard !mountingIDs.contains(profile.id) else { return }

        if isConnected(profile) {
            if let existing = SMBNetFSMounter.existingMount(for: profile) {
                let url = URL(fileURLWithPath: existing.mountPath)
                FinderSidebarService.registerIfNeeded(profile: profile, mountURL: url)
            }
            openInFinder(profile: profile)
            return
        }

        mountingIDs.insert(profile.id)
        defer { mountingIDs.remove(profile.id) }

        let password = KeychainService.loadPassword(for: profile.id)
        let result = SMBNetFSMounter.mount(profile: profile, password: password)

        switch result {
        case .success(let mountedURL):
            rememberMount(profileID: profile.id, path: mountedURL.path)
            connectedIDs.insert(profile.id)

            NSWorkspace.shared.open(mountedURL)

            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                guard let self else { return }
                if SMBNetFSMounter.isMountedAtPath(mountedURL.path) {
                    FinderSidebarService.registerIfNeeded(profile: profile, mountURL: mountedURL)
                }
                self.refreshStatus()
            }

        case .failed(let message):
            if profile.hasCredentials {
                showMountError(message, profile: profile)
            } else if let smbURL = profile.smbURLForMount {
                NSWorkspace.shared.open(smbURL)
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                    self?.refreshStatus()
                }
            } else {
                showMountError(message, profile: profile)
            }
        }
    }

    func openInFinder(profile: ServerProfile) {
        if let url = SMBNetFSMounter.isVolumeMounted(for: profile) {
            NSWorkspace.shared.open(url)
            return
        }

        if let storedPath = knownMountPaths[profile.id.uuidString],
           SMBNetFSMounter.isMountedAtPath(storedPath) {
            NSWorkspace.shared.open(URL(fileURLWithPath: storedPath))
        }
    }

    private func rememberMount(profileID: UUID, path: String) {
        knownMountPaths[profileID.uuidString] = path
    }

    private func persistKnownMounts() {
        UserDefaults.standard.set(knownMountPaths, forKey: knownMountsKey)
    }

    private func showMountError(_ message: String, profile: ServerProfile) {
        let alert = NSAlert()
        alert.messageText = "Impossible de monter \(profile.name)"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
