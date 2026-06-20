import Foundation
import NetFS

enum SMBNetFSMounter {
    enum MountResult {
        case success(URL)
        case failed(String)
    }

    struct SMBMountInfo: Equatable {
        let source: String
        let mountPath: String

        func matches(profile: ServerProfile) -> Bool {
            guard let parsed = parseSMBSourceHostShare(source) else { return false }
            guard hostsMatch(parsed.host, profile.ipAddress) else { return false }
            if profile.normalizedShare.isEmpty { return true }
            return parsed.share.caseInsensitiveCompare(profile.normalizedShare) == .orderedSame
        }
    }

    static func isVolumeMounted(for profile: ServerProfile) -> URL? {
        let mountedPaths = mountedVolumePaths()

        if let expected = shareMountPoint(for: profile), mountedPaths.contains(expected.path) {
            return expected
        }

        if let mount = listSMBMounts().first(where: { $0.matches(profile: profile) }) {
            return URL(fileURLWithPath: mount.mountPath)
        }

        if !profile.normalizedShare.isEmpty {
            let fallback = "/Volumes/\(profile.normalizedShare)"
            if mountedPaths.contains(fallback) {
                return URL(fileURLWithPath: fallback)
            }
        }

        return nil
    }

    static func isMountedAtPath(_ path: String) -> Bool {
        mountedVolumePaths().contains(path)
    }

    private static func mountedVolumePaths() -> Set<String> {
        Set(
            (FileManager.default.mountedVolumeURLs(
                includingResourceValuesForKeys: nil,
                options: [.skipHiddenVolumes]
            ) ?? []).map(\.path)
        )
    }

    private static func hostsMatch(_ mountHost: String, _ profileHost: String) -> Bool {
        mountHost.trimmingCharacters(in: .whitespaces).lowercased()
            == profileHost.trimmingCharacters(in: .whitespaces).lowercased()
    }

    private static func parseSMBSourceHostShare(_ source: String) -> (host: String, share: String)? {
        var remainder = source
        if remainder.hasPrefix("//") {
            remainder = String(remainder.dropFirst(2))
        }

        if let atIndex = remainder.firstIndex(of: "@") {
            remainder = String(remainder[remainder.index(after: atIndex)...])
        }

        let slashIndex = remainder.firstIndex(of: "/")
        let host = slashIndex.map { String(remainder[..<$0]) } ?? remainder
        let share = slashIndex.map {
            String(remainder[remainder.index(after: $0)...])
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } ?? ""

        let trimmedHost = host.trimmingCharacters(in: .whitespaces)
        guard !trimmedHost.isEmpty else { return nil }
        return (trimmedHost, share)
    }

    static func mount(profile: ServerProfile, password: String?) -> MountResult {
        guard let smbURL = profile.smbURLForMount else {
            return .failed("URL SMB invalide.")
        }

        if let existing = existingMount(for: profile) {
            return .success(URL(fileURLWithPath: existing.mountPath))
        }

        var lastStatus: Int32 = -1
        let openOptions = openOptions(for: profile)
        let user = userCF(for: profile)

        // 1. NetFS automatique — macOS monte sous /Volumes/{partage}
        if let result = attemptNetFS(
            smbURL: smbURL,
            mountPath: nil,
            mountOptions: NSMutableDictionary(),
            openOptions: openOptions,
            user: user,
            password: password,
            status: &lastStatus
        ) {
            return result
        }

        // 2. mount_smbfs sur /Volumes/{partage}
        if profile.hasCredentials, let shareMount = shareMountPoint(for: profile) {
            if let result = mountWithSMBFS(profile: profile, password: password, mountPoint: shareMount) {
                return result
            }
        }

        // 3. NetFS sur chemin explicite /Volumes/{partage}
        if let shareMount = shareMountPoint(for: profile) {
            let mountOptions = NSMutableDictionary()
            mountOptions[kNetFSMountAtMountDirKey] = kCFBooleanTrue

            if let result = attemptNetFS(
                smbURL: smbURL,
                mountPath: shareMount,
                mountOptions: mountOptions,
                openOptions: openOptions,
                user: user,
                password: password,
                status: &lastStatus
            ) {
                return result
            }
        }

        return .failed(friendlyMessage(for: lastStatus, profile: profile))
    }

    static func listSMBMounts() -> [SMBMountInfo] {
        let output = runCommand(executable: "/sbin/mount", arguments: ["-t", "smbfs"])?.stdout ?? ""
        return parseMountOutput(output)
    }

    static func existingMount(for profile: ServerProfile) -> SMBMountInfo? {
        if let url = isVolumeMounted(for: profile) {
            return SMBMountInfo(source: "", mountPath: url.path)
        }
        return listSMBMounts().first { $0.matches(profile: profile) }
    }

    // MARK: - NetFS

    private static func openOptions(for profile: ServerProfile) -> NSMutableDictionary {
        let options = NSMutableDictionary()
        options[kNAUIOptionKey] = profile.hasCredentials ? kNAUIOptionNoUI : kNAUIOptionAllowUI
        return options
    }

    private static func userCF(for profile: ServerProfile) -> CFString? {
        profile.hasCredentials ? profile.username as CFString : nil
    }

    private static func shareMountPoint(for profile: ServerProfile) -> URL? {
        guard !profile.normalizedShare.isEmpty else { return nil }
        return URL(fileURLWithPath: "/Volumes/\(profile.normalizedShare)")
    }

    private static func attemptNetFS(
        smbURL: URL,
        mountPath: URL?,
        mountOptions: NSMutableDictionary,
        openOptions: NSMutableDictionary,
        user: CFString?,
        password: String?,
        status: inout Int32
    ) -> MountResult? {
        var mountpoints: Unmanaged<CFArray>?
        let result = NetFSMountURLSync(
            smbURL as CFURL,
            mountPath as CFURL?,
            user,
            passwordCF(password),
            openOptions,
            mountOptions,
            &mountpoints
        )
        status = result
        guard result == noErr else { return nil }

        if let paths = mountpoints?.takeRetainedValue() as? [String], let first = paths.first {
            return .success(URL(fileURLWithPath: first))
        }
        if let mountPath {
            return .success(mountPath)
        }
        return nil
    }

    // MARK: - mount_smbfs

    private static func mountWithSMBFS(
        profile: ServerProfile,
        password: String?,
        mountPoint: URL
    ) -> MountResult? {
        let source = smbfsSource(for: profile, password: password)
        let result = runMountSMBFS(source: source, mountPoint: mountPoint.path)

        guard result.exitCode == 0, isMountedVolume(at: mountPoint.path) else {
            return nil
        }
        return .success(mountPoint)
    }

    private static func passwordCF(_ password: String?) -> CFString? {
        guard let password, !password.isEmpty else { return nil }
        return password as CFString
    }

    private static func smbfsSource(for profile: ServerProfile, password: String?) -> String {
        let host = profile.ipAddress
        let sharePath = profile.normalizedShare
        let smbUser = profile.username.replacingOccurrences(of: "\\", with: ";")

        let user = urlEncode(smbUser, allowed: .urlUserAllowed)
        let pass = urlEncode(password ?? "", allowed: .urlPasswordAllowed)

        if sharePath.isEmpty {
            return "//\(user):\(pass)@\(host)/"
        }
        return "//\(user):\(pass)@\(host)/\(urlEncode(sharePath, allowed: .urlPathAllowed))"
    }

    private static func urlEncode(_ value: String, allowed: CharacterSet) -> String {
        value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private struct CommandResult {
        let exitCode: Int32
        let stderr: String
    }

    private static func runMountSMBFS(source: String, mountPoint: String) -> CommandResult {
        runCommand(executable: "/sbin/mount_smbfs", arguments: [source, mountPoint])
            .map { CommandResult(exitCode: $0.exitCode, stderr: $0.stderr) }
            ?? CommandResult(exitCode: 1, stderr: "mount_smbfs indisponible.")
    }

    private struct RawCommandResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    @discardableResult
    private static func runCommand(executable: String, arguments: [String]) -> RawCommandResult? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            process.waitUntilExit()

            let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return RawCommandResult(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
        } catch {
            return nil
        }
    }

    private static func isMountedVolume(at path: String) -> Bool {
        isMountedAtPath(path)
    }

    private static func parseMountOutput(_ output: String) -> [SMBMountInfo] {
        output
            .split(separator: "\n")
            .compactMap { line in
                let text = String(line)
                guard
                    let onRange = text.range(of: " on /Volumes/"),
                    let parenRange = text.range(of: " (", range: onRange.upperBound..<text.endIndex)
                else { return nil }

                let source = String(text[..<onRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let mountPath = String(text[onRange.upperBound..<parenRange.lowerBound])
                guard source.hasPrefix("//"), mountPath.hasPrefix("/Volumes/") else { return nil }
                return SMBMountInfo(source: source, mountPath: mountPath)
            }
    }

    private static func parseSMBSource(_ source: String) -> URLComponents? {
        guard let parsed = parseSMBSourceHostShare(source) else { return nil }
        var components = URLComponents()
        components.host = parsed.host
        if !parsed.share.isEmpty {
            components.path = "/\(parsed.share)"
        }
        return components
    }

    private static func friendlyMessage(for status: Int32, profile: ServerProfile) -> String {
        let codeHint: String
        switch status {
        case 2:
            codeHint = "Partage introuvable (vérifiez le nom du partage)."
        case 13:
            codeHint = "Permission refusée (vérifiez identifiant et mot de passe)."
        case 51:
            codeHint = "Réseau injoignable (vérifiez l'adresse IP)."
        case 89:
            codeHint = "Opération en cours ou serveur occupé, réessayez."
        default:
            codeHint = status >= 0 ? "Erreur système \(status)." : "Montage impossible."
        }

        let shareHint = profile.normalizedShare.isEmpty
            ? "Indiquez le nom du partage SMB dans les réglages."
            : "Partage : \(profile.normalizedShare)"

        return """
        \(codeHint)
        Serveur : \(profile.name)
        \(shareHint)
        """
    }
}
