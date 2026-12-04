import Foundation
import Security

/// Who signed an app or binary. Ad-hoc/unsigned third-party apps are a red flag
/// (e.g. cracked apps re-signed locally).
enum SignStatus: Hashable, Sendable {
    case developer(team: String)
    case apple
    case adhoc
    case unsigned

    var label: String {
        switch self {
        case .developer(let t): L("Developer ID · {}", t)
        case .apple: L("Apple")
        case .adhoc: L("Ad-hoc (tidak resmi)")
        case .unsigned: L("Tidak ditandatangani")
        }
    }
    var suspicious: Bool { self == .adhoc || self == .unsigned }

    static func of(_ url: URL) -> SignStatus {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return .unsigned }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return .unsigned }
        if let team = d[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty { return .developer(team: team) }
        if let flags = (d[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value, flags & 0x2 != 0 { return .adhoc }
        if let certs = d[kSecCodeInfoCertificates as String] as? [Any], !certs.isEmpty { return .apple }
        return d[kSecCodeInfoIdentifier as String] == nil ? .unsigned : .adhoc
    }
}
