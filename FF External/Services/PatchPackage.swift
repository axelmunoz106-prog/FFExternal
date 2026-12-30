//
//  PatchPackage.swift
//  FF External
//
//  Abre los paquetes .3105/.3106 del external de referencia (formato de Moon).
//  Traen una cabecera con un plist (envelope) y el proyecto (las reglas con el
//  archivo de reemplazo) cifrado con AES-GCM:
//    clave       = PBKDF2-HMAC-SHA256(contraseña, kdfSalt, kdfIterations, 32)
//    AAD clave   = "3105PATCH/v<version>/key/<uuid>"
//    AAD datos   = "3105PATCH/v<version>/payload/<uuid>"
//  El proyecto descifrado es un plist con project.rules[] y cada regla trae
//  bundleID, relativePath y replacementData.
//

import Foundation
import CryptoKit
import CommonCrypto

struct PackageRule {
    let bundleID: String
    let relativePath: String
    let data: Data
}

struct PatchPackage {
    let name: String
    let rules: [PackageRule]
}

enum PatchPackageError: LocalizedError {
    case notPackage
    case badPassword
    case corrupt

    var errorDescription: String? {
        switch self {
        case .notPackage:
            return "El archivo no es un paquete .3105 válido."
        case .badPassword:
            return "La contraseña del paquete no es correcta."
        case .corrupt:
            return "El paquete está dañado o no trae archivos para aplicar."
        }
    }
}

enum PatchPackageReader {
    static func decode(_ raw: Data, password: String) throws -> PatchPackage {
        guard let start = raw.range(of: Data("bplist00".utf8)) else {
            throw PatchPackageError.notPackage
        }
        guard let envelope = try? PropertyListSerialization.propertyList(from: raw.subdata(in: start.lowerBound..<raw.count),
                                                                         options: [],
                                                                         format: nil) as? [String: Any],
              let salt = envelope["kdfSalt"] as? Data,
              let iterations = (envelope["kdfIterations"] as? NSNumber)?.intValue,
              let wrapped = envelope["wrappedContentKey"] as? Data,
              let encryptedPayload = envelope["encryptedPayload"] as? Data,
              let packageID = envelope["packageID"] as? String else {
            throw PatchPackageError.notPackage
        }

        let version = (envelope["keyAADVersion"] as? NSNumber)?.intValue
            ?? (envelope["schemaVersion"] as? NSNumber)?.intValue
            ?? 3
        let kek = pbkdf2(password: Data(password.utf8), salt: salt, iterations: iterations)
        guard let contentKey = open(wrapped, key: kek, aad: Data("3105PATCH/v\(version)/key/\(packageID)".utf8)) else {
            throw PatchPackageError.badPassword
        }
        guard let plain = open(encryptedPayload, key: contentKey, aad: Data("3105PATCH/v\(version)/payload/\(packageID)".utf8)),
              let root = try? PropertyListSerialization.propertyList(from: plain, options: [], format: nil) as? [String: Any],
              let project = root["project"] as? [String: Any],
              let ruleList = project["rules"] as? [[String: Any]] else {
            throw PatchPackageError.corrupt
        }

        var rules: [PackageRule] = []
        for rule in ruleList {
            guard let bundleID = rule["bundleID"] as? String,
                  let relativePath = rule["relativePath"] as? String,
                  let data = rule["replacementData"] as? Data,
                  !data.isEmpty else { continue }
            rules.append(PackageRule(bundleID: bundleID, relativePath: relativePath, data: data))
        }
        guard !rules.isEmpty else { throw PatchPackageError.corrupt }
        return PatchPackage(name: project["name"] as? String ?? "Parche", rules: rules)
    }

    private static func pbkdf2(password: Data, salt: Data, iterations: Int) -> Data {
        var output = Data(count: 32)
        let pwd = [UInt8](password)
        _ = output.withUnsafeMutableBytes { out in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                     pwd, pwd.count,
                                     saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                     UInt32(max(1, iterations)),
                                     out.bindMemory(to: UInt8.self).baseAddress,
                                     32)
            }
        }
        return output
    }

    private static func open(_ box: Data, key: Data, aad: Data) -> Data? {
        guard box.count > 28,
              let nonce = try? AES.GCM.Nonce(data: box.prefix(12)),
              let sealed = try? AES.GCM.SealedBox(nonce: nonce,
                                                  ciphertext: box.dropFirst(12).dropLast(16),
                                                  tag: box.suffix(16)) else {
            return nil
        }
        return try? AES.GCM.open(sealed, using: SymmetricKey(data: key), authenticating: aad)
    }
}
