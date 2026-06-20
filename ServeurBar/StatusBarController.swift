import AppKit
import Combine

@MainActor
final class StatusBarController {
    private let profileStore: ProfileStore
    private let mountService: MountService
    private let statusItem: NSStatusItem
    private var cancellables = Set<AnyCancellable>()

    private let openSettingsHandler: () -> Void

    private var badgeView: NSView?

    init(profileStore: ProfileStore, mountService: MountService, openSettings: @escaping () -> Void) {
        self.profileStore = profileStore
        self.mountService = mountService
        self.openSettingsHandler = openSettings
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        configureObservers()
        updateIcon()
        rebuildMenu()
    }

    private func configureObservers() {
        profileStore.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.rebuildMenu()
                }
            }
            .store(in: &cancellables)

        mountService.$connectedIDs
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateIcon()
                    self?.rebuildMenu()
                }
            }
            .store(in: &cancellables)
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }

        button.image = WhiteStatusBarIcon.make()
        button.symbolConfiguration = nil
        button.contentTintColor = nil
        button.image?.isTemplate = false

        updateConnectionBadge(visible: mountService.hasAnyConnection)
    }

    private func updateConnectionBadge(visible: Bool) {
        guard let button = statusItem.button else { return }

        if visible {
            if badgeView == nil {
                let dot = NSView(frame: NSRect(x: 13, y: 11, width: 7, height: 7))
                dot.wantsLayer = true
                dot.layer?.backgroundColor = NSColor.systemGreen.cgColor
                dot.layer?.cornerRadius = 3.5
                dot.layer?.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor
                dot.layer?.borderWidth = 0.5
                button.addSubview(dot)
                badgeView = dot
            }
            badgeView?.isHidden = false
        } else {
            badgeView?.isHidden = true
        }
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        if profileStore.profiles.isEmpty {
            let emptyItem = NSMenuItem(title: "Aucun serveur configuré", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        } else {
            for profile in profileStore.profiles {
                let item = makeMenuItem(for: profile)
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Réglages…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quitter ServerMounter", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func connectToServer(_ sender: NSMenuItem) {
        guard let profile = sender.representedObject as? ServerProfile else { return }
        mountService.mount(profile: profile)
    }

    private func makeMenuItem(for profile: ServerProfile) -> NSMenuItem {
        let connected = mountService.isConnected(profile)
        let bullet = connected ? "●" : "○"
        let title = "\(bullet)  \(profile.name)    \(profile.ipAddress)"

        let attributed = NSMutableAttributedString(string: title)
        let bulletColor = connected ? NSColor.systemGreen : NSColor.secondaryLabelColor
        attributed.addAttribute(.foregroundColor, value: bulletColor, range: NSRange(location: 0, length: 1))

        let item = NSMenuItem()
        item.attributedTitle = attributed
        item.target = self
        item.action = #selector(connectToServer(_:))
        item.representedObject = profile
        return item
    }

    @objc private func openSettings() {
        openSettingsHandler()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

private enum WhiteStatusBarIcon {
    static func make() -> NSImage {
        guard let symbol = NSImage(systemSymbolName: "server.rack", accessibilityDescription: "ServerMounter") else {
            return NSImage()
        }

        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let configured = symbol.withSymbolConfiguration(config) ?? symbol

        guard let symbolCG = configured.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return NSImage()
        }

        let drawRect = NSRect(x: 1, y: 1, width: 16, height: 16)
        let size = NSSize(width: 18, height: 18)

        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }

            context.saveGState()
            context.translateBy(x: drawRect.origin.x, y: drawRect.origin.y)
            context.scaleBy(
                x: drawRect.width / CGFloat(symbolCG.width),
                y: drawRect.height / CGFloat(symbolCG.height)
            )
            context.clip(to: CGRect(x: 0, y: 0, width: symbolCG.width, height: symbolCG.height), mask: symbolCG)
            context.setFillColor(NSColor.white.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: symbolCG.width, height: symbolCG.height))
            context.restoreGState()

            return true
        }

        image.isTemplate = false
        return image
    }
}
