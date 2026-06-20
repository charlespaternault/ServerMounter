# ServerMounter

Application macOS (barre de menu) pour monter des partages SMB en un clic.

## Fonctionnalités

- Icône serveur dans la barre de menu
- Pastille verte quand un serveur est connecté
- Profils configurables : nom, IP, partage SMB, identifiant, mot de passe (Trousseau)
- Montage silencieux via NetFS / `mount_smbfs`
- Ouverture automatique dans le Finder

## Prérequis

- macOS 14.0 ou plus récent
- Xcode (pour compiler)

## Compilation

```bash
./build.sh
```

L’application est générée dans `build/ServerMounter.app`.

## Utilisation

1. Lancez `build/ServerMounter.app`
2. Menu barre → **Réglages…** pour ajouter un serveur
3. Renseignez au minimum le **nom**, l’**IP** et le **partage** SMB
4. Cliquez sur le profil dans le menu pour monter

## Licence

MIT
