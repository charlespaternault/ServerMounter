import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var profileStore: ProfileStore

    @State private var name = ""
    @State private var ipAddress = ""
    @State private var share = ""
    @State private var username = ""
    @State private var password = ""

    var body: some View {
        Form {
            Section {
                TextField("Nom du serveur", text: $name)
                TextField("Adresse IP", text: $ipAddress)
                TextField("Partage (ex. homes, public)", text: $share)
                TextField("Identifiant", text: $username)
                SecureField("Mot de passe", text: $password)

                HStack {
                    Spacer()
                    Button("Ajouter") {
                        addProfile()
                    }
                    .disabled(!canAddProfile)
                }
            } header: {
                Text("Nouveau profil")
            } footer: {
                Text("Le champ « Partage » est souvent obligatoire (nom du dossier partagé sur le NAS). Identifiant et mot de passe sont stockés dans le Trousseau macOS.")
            }

            Section {
                if profileStore.profiles.isEmpty {
                    Text("Aucun serveur enregistré")
                        .foregroundStyle(.secondary)
                } else {
                    List {
                        ForEach(profileStore.profiles) { profile in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(profile.name)
                                        .fontWeight(.medium)
                                    Text(profile.ipAddress)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if !profile.normalizedShare.isEmpty {
                                        Text("Partage : \(profile.normalizedShare)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    if !profile.username.isEmpty {
                                        Text(profile.username)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer()

                                Button(role: .destructive) {
                                    profileStore.delete(profile: profile)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .onDelete(perform: profileStore.delete)
                    }
                    .frame(minHeight: 180)
                }
            } header: {
                Text("Profils enregistrés")
            } footer: {
                Text("Si un profil existant ne monte pas, supprimez-le et recréez-le avec le nom du partage.")
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 500, height: 560)
    }

    private var canAddProfile: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !ipAddress.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func addProfile() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedIP = ipAddress.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty, !trimmedIP.isEmpty else { return }

        profileStore.add(
            name: trimmedName,
            ipAddress: trimmedIP,
            share: share,
            username: username,
            password: password
        )

        name = ""
        ipAddress = ""
        share = ""
        username = ""
        password = ""
    }
}
