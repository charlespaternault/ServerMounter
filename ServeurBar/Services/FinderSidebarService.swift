import AppKit
import CoreServices
import Foundation

enum FinderSidebarService {
    private static let locationsListID = "com.apple.LSSharedFileList.FavoriteVolumes" as CFString
    private static let favoritesListID = "com.apple.LSSharedFileList.FavoriteItems" as CFString
    private static let registeredKey = "registeredSidebarMountPaths"

    private static var registeredPaths: Set<String> = {
        Set(UserDefaults.standard.stringArray(forKey: registeredKey) ?? [])
    }()

    static func cleanupBrokenEntries() {
        guard !UserDefaults.standard.bool(forKey: "brokenSMBFavoritesCleaned") else { return }
        removeBrokenSMBFavorites()
        UserDefaults.standard.set(true, forKey: "brokenSMBFavoritesCleaned")
    }

    /// Ajoute le volume monté dans Emplacements et Favoris — une seule fois par chemin.
    static func registerIfNeeded(profile: ServerProfile, mountURL: URL) {
        guard isAccessibleMount(mountURL) else { return }

        let path = mountURL.standardizedFileURL.path
        let displayName = profile.name.isEmpty ? profile.normalizedShare : profile.name

        if listContains(listID: locationsListID, url: mountURL)
            || listContains(listID: favoritesListID, url: mountURL) {
            markRegistered(path)
            return
        }

        _ = addToSidebarList(locationsListID, url: mountURL, displayName: displayName)
        _ = addToSidebarList(favoritesListID, url: mountURL, displayName: displayName)

        markRegistered(path)
        NSWorkspace.shared.noteFileSystemChanged(path)
    }

    static func revealInFinder(mountURL: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([mountURL])
    }

    private static func markRegistered(_ path: String) {
        registeredPaths.insert(path)
        UserDefaults.standard.set(Array(registeredPaths), forKey: registeredKey)
    }

    @discardableResult
    private static func addToSidebarList(_ listID: CFString, url: URL, displayName: String) -> Bool {
        guard let list = LSSharedFileListCreate(nil, listID, nil)?.takeRetainedValue() else { return false }

        let item = LSSharedFileListInsertItemURL(
            list,
            kLSSharedFileListItemBeforeFirst.takeUnretainedValue(),
            displayName as CFString,
            nil,
            url as CFURL,
            nil,
            nil
        )

        return item != nil
    }

    private static func listContains(listID: CFString, url: URL) -> Bool {
        guard let list = LSSharedFileListCreate(nil, listID, nil)?.takeRetainedValue() else { return false }
        guard let snapshot = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem] else {
            return false
        }

        let targetPath = url.standardizedFileURL.path
        for item in snapshot {
            guard let itemURL = copyItemURL(item) else { continue }
            if itemURL.standardizedFileURL.path == targetPath {
                return true
            }
        }
        return false
    }

    private static func isAccessibleMount(_ mountURL: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: mountURL.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private static func removeBrokenSMBFavorites() {
        guard let list = LSSharedFileListCreate(nil, favoritesListID, nil)?.takeRetainedValue() else { return }
        guard let snapshot = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem] else {
            return
        }

        for item in snapshot {
            guard let url = copyItemURL(item), url.scheme?.lowercased() == "smb" else { continue }
            LSSharedFileListItemRemove(list, item)
        }
    }

    private static func copyItemURL(_ item: LSSharedFileListItem) -> URL? {
        var error: Unmanaged<CFError>?
        guard let cfURL = LSSharedFileListItemCopyResolvedURL(item, 0, &error) else { return nil }
        return (cfURL.takeRetainedValue() as URL)
    }
}
