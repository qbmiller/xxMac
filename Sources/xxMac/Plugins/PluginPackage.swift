import Foundation
import Security

struct PluginPackageMetadata {
    let id: String
    let name: String
    let factoryClass: String

    init(info: [String: Any]) throws {
        guard info["XXMacPluginAPIVersion"] as? Int == 1 else {
            throw PluginPackageError.incompatibleAPI
        }
        guard let id = info["CFBundleIdentifier"] as? String,
              id.range(of: #"^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+$"#, options: .regularExpression) != nil,
              let name = info["CFBundleName"] as? String, !name.isEmpty,
              let factoryClass = info["NSPrincipalClass"] as? String, !factoryClass.isEmpty else {
            throw PluginPackageError.invalidPackage
        }
        self.id = id
        self.name = name
        self.factoryClass = factoryClass
    }
}

enum PluginPackageError: LocalizedError {
    case invalidPackage, incompatibleAPI, untrustedSignature, alreadyInstalled, restartRequired, missingFactory

    var errorDescription: String? {
        let key: String
        switch self {
        case .invalidPackage: key = "invalid_package"
        case .incompatibleAPI: key = "incompatible_api"
        case .untrustedSignature: key = "untrusted_signature"
        case .alreadyInstalled: key = "already_installed"
        case .restartRequired: key = "restart_required"
        case .missingFactory: key = "missing_factory"
        }
        return L10n.t("plugins.error.\(key)")
    }
}

enum PluginSignature {
    static func validate(plugin: URL, host: URL) throws {
        guard let pluginSigner = signer(at: plugin), let hostSigner = signer(at: host),
              pluginSigner == hostSigner else {
            throw PluginPackageError.untrustedSignature
        }
    }

    private enum Signer: Equatable {
        case team(String)
        case certificate(Data)
    }

    private static func signer(at url: URL) -> Signer? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess,
              let code,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue:
                kSecCSStrictValidate | kSecCSCheckAllArchitectures), nil) == errSecSuccess else {
            return nil
        }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
                == errSecSuccess,
              let info = information as? [String: Any],
              let leaf = (info[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first else {
            return nil
        }
        // An exact leaf also supports local builds signed with a fixed development certificate.
        // For a Team ID match, require an Apple-issued signing identity as well.
        if let team = info[kSecCodeInfoTeamIdentifier as String] as? String, !team.isEmpty {
            var requirement: SecRequirement?
            if SecRequirementCreateWithString("anchor apple generic" as CFString, [], &requirement) == errSecSuccess,
               let requirement,
               SecStaticCodeCheckValidity(code, [], requirement) == errSecSuccess {
                return .team(team)
            }
        }
        return .certificate(SecCertificateCopyData(leaf) as Data)
    }
}
