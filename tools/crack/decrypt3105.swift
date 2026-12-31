// Abre paquetes .3105/.3106 de Moon (cabecera bplist + proyecto cifrado con
// AES-GCM) y deja el archivo de reemplazo de cada regla como <paquete>_<i>.bin.
//
// Uso: swift decrypt3105.swift <carpeta de paquetes> <carpeta de salida>
// La contraseña de estos paquetes es moonxcheat.

import Foundation
import CryptoKit
import CommonCrypto

func pbkdf2(_ password: Data, _ salt: Data, _ iterations: Int) -> Data {
    var out = Data(count: 32)
    let pwd = [UInt8](password)
    _ = out.withUnsafeMutableBytes { o in
        salt.withUnsafeBytes { s in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pwd, pwd.count,
                s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(max(1, iterations)),
                o.bindMemory(to: UInt8.self).baseAddress, 32)
        }
    }
    return out
}

func open(_ box: Data, _ key: Data, _ aad: Data) -> Data? {
    guard box.count > 28 else { return nil }
    let nonce = try! AES.GCM.Nonce(data: box.prefix(12))
    let sealed = try! AES.GCM.SealedBox(nonce: nonce,
                                        ciphertext: box.dropFirst(12).dropLast(16),
                                        tag: box.suffix(16))
    return try? AES.GCM.open(sealed, using: SymmetricKey(data: key), authenticating: aad)
}

let args = CommandLine.arguments
guard args.count == 3 else {
    print("uso: decrypt3105.swift <paquetes> <salida>")
    exit(1)
}
let fm = FileManager.default
try? fm.createDirectory(atPath: args[2], withIntermediateDirectories: true)
for name in try! fm.contentsOfDirectory(atPath: args[1]).sorted() {
    guard name.hasSuffix(".3105") || name.hasSuffix(".3106") else { continue }
    let raw = try! Data(contentsOf: URL(fileURLWithPath: args[1] + "/" + name))
    guard let start = raw.range(of: Data("bplist00".utf8)) else { continue }
    let plist = raw.subdata(in: start.lowerBound..<raw.count)
    guard let env = try? PropertyListSerialization.propertyList(from: plist, options: [], format: nil) as? [String: Any],
          let salt = env["kdfSalt"] as? Data,
          let iterations = (env["kdfIterations"] as? NSNumber)?.intValue,
          let wrapped = env["wrappedContentKey"] as? Data,
          let enc = env["encryptedPayload"] as? Data,
          let pid = env["packageID"] as? String else { continue }
    let version = (env["keyAADVersion"] as? NSNumber)?.intValue
        ?? (env["schemaVersion"] as? NSNumber)?.intValue ?? 3
    let kek = pbkdf2(Data("moonxcheat".utf8), salt, iterations)
    guard let contentKey = open(wrapped, kek, Data("3105PATCH/v\(version)/key/\(pid)".utf8)),
          let plain = open(enc, contentKey, Data("3105PATCH/v\(version)/payload/\(pid)".utf8)),
          let root = try? PropertyListSerialization.propertyList(from: plain, options: [], format: nil) as? [String: Any],
          let project = root["project"] as? [String: Any],
          let rules = project["rules"] as? [[String: Any]] else { continue }
    let stem = (name as NSString).deletingPathExtension
    for (i, rule) in rules.enumerated() {
        guard let data = rule["replacementData"] as? Data, !data.isEmpty else { continue }
        let out = args[2] + "/" + stem + "_\(i).bin"
        try? data.write(to: URL(fileURLWithPath: out))
        print("\(name) rule \(i): \(data.count) bytes -> \(out)")
    }
}
