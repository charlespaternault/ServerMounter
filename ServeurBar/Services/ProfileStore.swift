import Foundation

@MainActor
final class ProfileStore: ObservableObject {
    @Published private(set) var profiles: [ServerProfile] = []

    private let storageKey = "serverProfiles"

    init() {
        load()
    }

    func add(name: String, ipAddress: String, share: String, username: String, password: String) {
        let profile = ServerProfile(
            name: name,
            ipAddress: ipAddress,
            username: username.trimmingCharacters(in: .whitespaces),
            share: share.trimmingCharacters(in: .whitespaces)
        )

        if !password.isEmpty {
            try? KeychainService.savePassword(password, for: profile.id)
        }

        profiles.append(profile)
        save()
    }

    func delete(profile: ServerProfile) {
        KeychainService.deletePassword(for: profile.id)
        profiles.removeAll { $0.id == profile.id }
        save()
    }

    func delete(at offsets: IndexSet) {
        for index in offsets {
            KeychainService.deletePassword(for: profiles[index].id)
        }
        profiles.remove(atOffsets: offsets)
        save()
    }

    private func load() {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let decoded = try? JSONDecoder().decode([ServerProfile].self, from: data)
        else { return }
        profiles = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
