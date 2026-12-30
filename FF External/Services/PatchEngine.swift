//
//  PatchEngine.swift
//  FF External
//
//  Los parches de cada función se leen de FFExternalOffsets.json, que va en el
//  Resources de la app. Cada parche dice dónde escribir (offset desde la base
//  del ejecutable de Free Fire) y qué bytes poner al prender y al apagar.
//

import Foundation

final class PatchEngine {
    struct Patch {
        let offset: UInt64
        let on: Data
        let off: Data
    }

    private(set) var patches: [String: Patch] = [:]

    init(resource: String = "FFExternalOffsets", bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: resource, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["patches"] as? [String: Any] else { return }

        for (identifier, value) in entries {
            guard let dict = value as? [String: Any],
                  let offset = (dict["offset"] as? NSNumber)?.uint64Value,
                  let on = PatchEngine.hexData(dict["on"]),
                  let off = PatchEngine.hexData(dict["off"]) else { continue }
            patches[identifier] = Patch(offset: offset, on: on, off: off)
        }
    }

    func hasPatch(for identifier: String) -> Bool {
        patches[identifier] != nil
    }

    /// Escribe los bytes del parche en la memoria del juego.
    @discardableResult
    func apply(identifier: String, on: Bool, memory: ProcessMemory) -> Bool {
        guard let patch = patches[identifier], memory.isAttached, memory.imageBase != 0 else { return false }
        return memory.write(address: memory.imageBase + patch.offset, bytes: on ? patch.on : patch.off)
    }

    static func hexData(_ value: Any?) -> Data? {
        guard let hex = value as? String else { return nil }
        let clean = hex.filter { !$0.isWhitespace }
        guard !clean.isEmpty, clean.count % 2 == 0 else { return nil }

        var data = Data()
        var index = clean.startIndex
        while index < clean.endIndex {
            let next = clean.index(index, offsetBy: 2)
            guard let byte = UInt8(clean[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }
}
