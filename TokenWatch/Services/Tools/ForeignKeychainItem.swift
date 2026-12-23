//
//  ForeignKeychainItem.swift
//  TokenWatch
//

import Foundation
import Security

/// A login another program keeps in the Keychain. Reading such an item ourselves makes macOS ask for the password,
/// so it goes through Apple's `security` tool, and only when the item already trusts that tool.
nonisolated struct ForeignKeychainItem {
    let service: String
    let account: String

    private static let tool = "/usr/bin/security"

    func secret() -> String? {
        guard isReadable else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.tool)
        process.arguments = ["find-generic-password", "-s", service, "-a", account, "-w"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        guard (try? process.run()) != nil else { return nil }
        guard exited.wait(timeout: .now() + 5) == .success else {
            process.terminate()
            return nil
        }
        // A login is far smaller than the pipe's buffer, so reading after the exit cannot hang
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return process.terminationStatus == 0 && !text.isEmpty ? text : nil
    }

    /// Whether the item is there and `security` may read it without a prompt. Looks only at its access list, never at
    /// the secret, so this does not prompt either. The calls are deprecated, but nothing else can read that list.
    var isReadable: Bool {
        var item: SecKeychainItem?
        var keychain: SecKeychain?
        var state = SecKeychainStatus()
        var access: SecAccess?
        var list: CFArray?
        guard SecKeychainFindGenericPassword(nil, UInt32(service.utf8.count), service, UInt32(account.utf8.count), account, nil, nil, &item) == errSecSuccess,
              let item, SecKeychainItemCopyKeychain(item, &keychain) == errSecSuccess,
              // A locked Keychain asks for its password whoever reads it
              SecKeychainGetStatus(keychain, &state) == errSecSuccess, state & SecKeychainStatus(kSecUnlockStateStatus) != 0,
              SecKeychainItemCopyAccess(item, &access) == errSecSuccess,
              let access, SecAccessCopyACLList(access, &list) == errSecSuccess,
              let entries = list as? [SecACL] else { return false }

        var isTrusted = false
        for entry in entries {
            let uses = SecACLCopyAuthorizations(entry) as? [String] ?? []
            var apps: CFArray?
            var description: CFString?
            var prompt = SecKeychainPromptSelector()
            guard SecACLCopyContents(entry, &apps, &description, &prompt) == errSecSuccess else { continue }
            if uses.contains(kSecACLAuthorizationDecrypt as String) {
                // No list at all means every app may read it
                isTrusted = isTrusted || (apps as? [SecTrustedApplication])?.contains { Self.path(of: $0) == Self.tool } ?? true
            }
            // A second check of macOS: which groups of programs may read the item. Without Apple's tools it prompts.
            if uses.contains(kSecACLAuthorizationPartitionID as String),
               !Self.partitions(fromHex: description as String? ?? "").contains("apple-tool:") {
                return false
            }
        }
        return isTrusted
    }

    private static func path(of app: SecTrustedApplication) -> String? {
        var data: CFData?
        guard SecTrustedApplicationCopyData(app, &data) == errSecSuccess, let data = data as Data? else { return nil }
        return String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
    }

    /// The groups are kept as a property list, written in hex
    static func partitions(fromHex hex: String) -> [String] {
        let digits = hex.compactMap(\.hexDigitValue)
        guard digits.count == hex.count, digits.count.isMultiple(of: 2) else { return [] }
        let data = Data(stride(from: 0, to: digits.count, by: 2).map { UInt8(digits[$0] * 16 + digits[$0 + 1]) })
        let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return list?["Partitions"] as? [String] ?? []
    }
}
