//
//  PatchManager.swift
//  FF External
//
//  Aplica reemplazos dentro de la carpeta del juego con respaldo del archivo
//  original y permite quitar un parche o restaurar todo.
//
//  Los respaldos y el manifiesto viven en la carpeta privada de la app
//  (Application Support/FFExternal), así que sobreviven a que se cierre el
//  juego. Para tocar la carpeta del juego se usa el escape worse_query, igual
//  que en la pantalla CARPETA DEL JUEGO.
//

import Foundation

/// Un archivo que se reemplaza dentro de la carpeta del juego.
struct ReplacementFile {
    /// Ruta relativa a la carpeta del juego, por ejemplo
    /// "Documents/contentcache/Optional/ios/gameassetbundles/shaders...".
    let relativePath: String
    let data: Data
}

struct InstalledFile: Codable, Hashable {
    let relativePath: String
    let backupName: String
    let originalSize: Int
}

struct InstalledPatch: Codable, Identifiable, Hashable {
    let id: UUID
    let name: String
    let bundleID: String
    let appliedAt: Date
    let files: [InstalledFile]
}

enum PatchError: LocalizedError {
    case gameRunning(String)
    case containerUnavailable
    case anotherPatchOwns(path: String, owner: String)
    case invalidPath
    case emptyReplacement
    case targetMissing(String)
    case backupFailed(String)
    case writeFailed(String)
    case backupMissing

    var errorDescription: String? {
        switch self {
        case .gameRunning(let name):
            return "Cierra \(name) antes de tocar sus archivos."
        case .containerUnavailable:
            return "No se pudo abrir la carpeta del juego. Entra primero en CARPETA DEL JUEGO."
        case .anotherPatchOwns(let path, let owner):
            return "Otro parche ya ocupa \(path) (\(owner)). Quítalo primero."
        case .invalidPath:
            return "La ruta del archivo no es válida: tiene que ser relativa a la carpeta del juego y sin «..»."
        case .emptyReplacement:
            return "El archivo de reemplazo está vacío."
        case .targetMissing(let path):
            return "El juego no tiene \(path). Abre el juego una vez o revisa la ruta."
        case .backupFailed(let reason):
            return "No se pudo guardar la copia del original: \(reason)"
        case .writeFailed(let reason):
            return "No se pudo escribir en la carpeta del juego: \(reason)"
        case .backupMissing:
            return "Falta la copia de seguridad del archivo original."
        }
    }
}

/// Librería de parches en disco: manifiesto + copias de seguridad.
struct PatchLibrary {
    struct Manifest: Codable {
        var patches: [InstalledPatch] = []
    }

    let root: URL

    init(root: URL) {
        self.root = root
    }

    var manifestURL: URL { root.appendingPathComponent("patches.json") }
    var backupsURL: URL { root.appendingPathComponent("backups", isDirectory: true) }

    func load() -> Manifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else {
            return Manifest()
        }
        return manifest
    }

    func save(_ manifest: Manifest) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)
    }

    // MARK: - Aplicar

    /// Pide el escape para la carpeta del juego. Si el escape no está
    /// disponible pero la carpeta ya se puede leer (simulador, pruebas), sigue
    /// sin handle. Devuelve nil en ese caso o el handle a soltar después.
    private static func openAccess(_ containerPath: String) throws -> Int64? {
        let handle = WorseQuery.consume(path: containerPath, group: AppGroups.current, writable: true)
        if handle >= 0 { return handle }
        if FileManager.default.isReadableFile(atPath: containerPath) { return nil }
        throw PatchError.containerUnavailable
    }

    private static func closeAccess(_ handle: Int64?) {
        if let handle {
            WorseQuery.release(handle)
        }
    }

    func apply(name: String,
               bundleID: String,
               containerPath: String,
               replacement: ReplacementFile,
               manifest: inout Manifest) throws -> InstalledPatch {
        if GameProcess.isRunning(bundleID: bundleID) {
            throw PatchError.gameRunning(GameProcess.displayName(for: bundleID))
        }

        let relativePath = try PatchLibrary.normalized(replacement.relativePath)
        guard !replacement.data.isEmpty else { throw PatchError.emptyReplacement }

        if let owner = manifest.patches.first(where: { patch in
            patch.bundleID == bundleID && patch.files.contains { $0.relativePath == relativePath }
        }) {
            throw PatchError.anotherPatchOwns(path: relativePath, owner: owner.name)
        }

        let handle = try PatchLibrary.openAccess(containerPath)
        defer { PatchLibrary.closeAccess(handle) }

        let fm = FileManager.default
        let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(relativePath)
        guard fm.fileExists(atPath: targetURL.path) else {
            throw PatchError.targetMissing(relativePath)
        }

        let original: Data
        do {
            original = try Data(contentsOf: targetURL)
        } catch {
            throw PatchError.backupFailed(error.localizedDescription)
        }

        let patchID = UUID()
        let backupName = patchID.uuidString + ".bak"
        let backupURL = backupsURL.appendingPathComponent(backupName)
        do {
            try fm.createDirectory(at: backupsURL, withIntermediateDirectories: true)
            try original.write(to: backupURL, options: .atomic)
        } catch {
            throw PatchError.backupFailed(error.localizedDescription)
        }

        do {
            try replacement.data.write(to: targetURL, options: .atomic)
        } catch {
            try? fm.removeItem(at: backupURL)
            throw PatchError.writeFailed(error.localizedDescription)
        }

        let patch = InstalledPatch(id: patchID,
                                   name: name,
                                   bundleID: bundleID,
                                   appliedAt: Date(),
                                   files: [InstalledFile(relativePath: relativePath,
                                                         backupName: backupName,
                                                         originalSize: original.count)])
        manifest.patches.append(patch)

        do {
            try save(manifest)
        } catch {
            try? original.write(to: targetURL, options: .atomic)
            try? fm.removeItem(at: backupURL)
            manifest.patches.removeAll { $0.id == patchID }
            throw PatchError.writeFailed(error.localizedDescription)
        }
        return patch
    }

    /// Aplica varias reglas a la vez (los paquetes .3105 traen una o más).
    /// Comprueba choques de todas antes de tocar nada y, si falla una
    /// escritura, devuelve los originales que ya había cambiado.
    func applyRules(name: String,
                    bundleID: String,
                    containerPath: String,
                    rules: [ReplacementFile],
                    manifest: inout Manifest) throws -> InstalledPatch {
        if GameProcess.isRunning(bundleID: bundleID) {
            throw PatchError.gameRunning(GameProcess.displayName(for: bundleID))
        }
        guard !rules.isEmpty else { throw PatchError.emptyReplacement }

        var prepared: [(path: String, data: Data)] = []
        for rule in rules {
            let path = try PatchLibrary.normalized(rule.relativePath)
            guard !rule.data.isEmpty else { throw PatchError.emptyReplacement }
            if let owner = manifest.patches.first(where: { patch in
                patch.bundleID == bundleID && patch.files.contains { $0.relativePath == path }
            }) {
                throw PatchError.anotherPatchOwns(path: path, owner: owner.name)
            }
            if prepared.contains(where: { $0.path == path }) {
                throw PatchError.anotherPatchOwns(path: path, owner: name)
            }
            prepared.append((path, rule.data))
        }

        let handle = try PatchLibrary.openAccess(containerPath)
        defer { PatchLibrary.closeAccess(handle) }

        let fm = FileManager.default
        var originals: [Data] = []
        for item in prepared {
            let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(item.path)
            guard fm.fileExists(atPath: targetURL.path) else {
                throw PatchError.targetMissing(item.path)
            }
            do {
                originals.append(try Data(contentsOf: targetURL))
            } catch {
                throw PatchError.backupFailed(error.localizedDescription)
            }
        }

        let patchID = UUID()
        var backupURLs: [URL] = []
        do {
            try fm.createDirectory(at: backupsURL, withIntermediateDirectories: true)
            for (index, _) in prepared.enumerated() {
                let backupURL = backupsURL.appendingPathComponent("\(patchID.uuidString)-\(index).bak")
                try originals[index].write(to: backupURL, options: .atomic)
                backupURLs.append(backupURL)
            }
        } catch {
            backupURLs.forEach { try? fm.removeItem(at: $0) }
            throw PatchError.backupFailed(error.localizedDescription)
        }

        var written: [Int] = []
        do {
            for (index, item) in prepared.enumerated() {
                let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(item.path)
                try item.data.write(to: targetURL, options: .atomic)
                written.append(index)
            }
        } catch {
            for index in written {
                let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(prepared[index].path)
                try? originals[index].write(to: targetURL, options: .atomic)
            }
            backupURLs.forEach { try? fm.removeItem(at: $0) }
            throw PatchError.writeFailed(error.localizedDescription)
        }

        let files = prepared.enumerated().map { index, item in
            InstalledFile(relativePath: item.path,
                          backupName: backupURLs[index].lastPathComponent,
                          originalSize: originals[index].count)
        }
        let patch = InstalledPatch(id: patchID,
                                   name: name,
                                   bundleID: bundleID,
                                   appliedAt: Date(),
                                   files: files)
        manifest.patches.append(patch)

        do {
            try save(manifest)
        } catch {
            for (index, item) in prepared.enumerated() {
                let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(item.path)
                try? originals[index].write(to: targetURL, options: .atomic)
            }
            backupURLs.forEach { try? fm.removeItem(at: $0) }
            manifest.patches.removeAll { $0.id == patchID }
            throw PatchError.writeFailed(error.localizedDescription)
        }
        return patch
    }

    // MARK: - Quitar y restaurar

    func remove(patchID: UUID, containerPath: String, manifest: inout Manifest) throws {
        guard let index = manifest.patches.firstIndex(where: { $0.id == patchID }) else { return }
        let patch = manifest.patches[index]

        if GameProcess.isRunning(bundleID: patch.bundleID) {
            throw PatchError.gameRunning(GameProcess.displayName(for: patch.bundleID))
        }

        let handle = try PatchLibrary.openAccess(containerPath)
        defer { PatchLibrary.closeAccess(handle) }

        let fm = FileManager.default
        for file in patch.files {
            let backupURL = backupsURL.appendingPathComponent(file.backupName)
            guard fm.fileExists(atPath: backupURL.path) else { throw PatchError.backupMissing }
            let original = try Data(contentsOf: backupURL)
            let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(file.relativePath)
            do {
                try original.write(to: targetURL, options: .atomic)
            } catch {
                throw PatchError.writeFailed(error.localizedDescription)
            }
        }

        for file in patch.files {
            try? fm.removeItem(at: backupsURL.appendingPathComponent(file.backupName))
        }
        manifest.patches.remove(at: index)
        try save(manifest)
    }

    /// Devuelve todos los originales de ese juego y devuelve cuántos parches quitó.
    @discardableResult
    func restoreAll(bundleID: String, containerPath: String, manifest: inout Manifest) throws -> Int {
        let patches = manifest.patches.filter { $0.bundleID == bundleID }
        guard !patches.isEmpty else { return 0 }

        if GameProcess.isRunning(bundleID: bundleID) {
            throw PatchError.gameRunning(GameProcess.displayName(for: bundleID))
        }

        let handle = try PatchLibrary.openAccess(containerPath)
        defer { PatchLibrary.closeAccess(handle) }

        let fm = FileManager.default
        var restored = 0
        for patch in patches.reversed() {
            do {
                for file in patch.files {
                    let backupURL = backupsURL.appendingPathComponent(file.backupName)
                    guard fm.fileExists(atPath: backupURL.path) else { throw PatchError.backupMissing }
                    let original = try Data(contentsOf: backupURL)
                    let targetURL = URL(fileURLWithPath: containerPath).appendingPathComponent(file.relativePath)
                    try original.write(to: targetURL, options: .atomic)
                }
            } catch let error as PatchError {
                try? save(manifest)
                throw error
            } catch {
                try? save(manifest)
                throw PatchError.writeFailed(error.localizedDescription)
            }

            for file in patch.files {
                try? fm.removeItem(at: backupsURL.appendingPathComponent(file.backupName))
            }
            manifest.patches.removeAll { $0.id == patch.id }
            restored += 1
        }
        try save(manifest)
        return restored
    }

    // MARK: - Rutas

    /// Deja la ruta relativa limpia: sin barra inicial, sin "." y sin "..".
    static func normalized(_ path: String) throws -> String {
        var value = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("/") { value.removeFirst() }
        let parts = value.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard !parts.isEmpty, !parts.contains(".."), !parts.contains(".") else {
            throw PatchError.invalidPath
        }
        return parts.joined(separator: "/")
    }

    /// Busca dentro de la carpeta del juego archivos con ese mismo nombre y
    /// devuelve sus rutas relativas al contenedor.
    static func findTargets(named fileName: String, containerPath: String) -> [String] {
        guard !fileName.isEmpty else { return [] }

        let handle: Int64?
        do {
            handle = try openAccess(containerPath)
        } catch {
            return []
        }
        defer { closeAccess(handle) }

        let root = URL(fileURLWithPath: containerPath).appendingPathComponent("Documents/contentcache")
        guard let enumerator = FileManager.default.enumerator(at: root,
                                                              includingPropertiesForKeys: nil,
                                                              options: [.skipsHiddenFiles]) else {
            return []
        }

        let resolvedContainer = PatchLibrary.canonicalPath(containerPath)
        let prefix = resolvedContainer.hasSuffix("/") ? resolvedContainer : resolvedContainer + "/"
        var result: [String] = []
        for case let url as URL in enumerator {
            guard url.lastPathComponent == fileName else { continue }
            let path = url.path.hasPrefix(prefix) ? url.path : PatchLibrary.canonicalPath(url.path)
            if path.hasPrefix(prefix) {
                result.append(String(path.dropFirst(prefix.count)))
            }
        }
        return result.sorted()
    }

    /// Ruta real (sin symlinks como /var → /private/var) para poder comparar
    /// las rutas que devuelve el enumerador.
    static func canonicalPath(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

/// Estado publicado de los parches aplicados.
@MainActor
final class PatchManager: ObservableObject {
    @Published private(set) var patches: [InstalledPatch] = []
    @Published private(set) var busy = false

    private let library: PatchLibrary

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FFExternal", isDirectory: true)
        let library = PatchLibrary(root: base)
        self.library = library
        self.patches = library.load().patches
    }

    func patches(for bundleID: String) -> [InstalledPatch] {
        patches.filter { $0.bundleID == bundleID }
    }

    func apply(name: String,
               bundleID: String,
               containerPath: String,
               replacement: ReplacementFile) async throws {
        busy = true
        defer { busy = false }

        let library = self.library
        let currentPatches = patches
        let updated = try await Task.detached(priority: .userInitiated) { () -> [InstalledPatch] in
            var manifest = PatchLibrary.Manifest(patches: currentPatches)
            let patch = try library.apply(name: name,
                                          bundleID: bundleID,
                                          containerPath: containerPath,
                                          replacement: replacement,
                                          manifest: &manifest)
            _ = patch
            return manifest.patches
        }.value
        patches = updated
    }

    func applyRules(name: String,
                    bundleID: String,
                    containerPath: String,
                    rules: [ReplacementFile]) async throws {
        busy = true
        defer { busy = false }

        let library = self.library
        let currentPatches = patches
        let updated = try await Task.detached(priority: .userInitiated) { () -> [InstalledPatch] in
            var manifest = PatchLibrary.Manifest(patches: currentPatches)
            _ = try library.applyRules(name: name,
                                       bundleID: bundleID,
                                       containerPath: containerPath,
                                       rules: rules,
                                       manifest: &manifest)
            return manifest.patches
        }.value
        patches = updated
    }

    func remove(_ patch: InstalledPatch, containerPath: String) async throws {
        busy = true
        defer { busy = false }

        let library = self.library
        let currentPatches = patches
        let updated = try await Task.detached(priority: .userInitiated) { () -> [InstalledPatch] in
            var manifest = PatchLibrary.Manifest(patches: currentPatches)
            try library.remove(patchID: patch.id, containerPath: containerPath, manifest: &manifest)
            return manifest.patches
        }.value
        patches = updated
    }

    func restoreAll(bundleID: String, containerPath: String) async throws -> Int {
        busy = true
        defer { busy = false }

        let library = self.library
        let currentPatches = patches
        let result = try await Task.detached(priority: .userInitiated) { () -> (count: Int, patches: [InstalledPatch]) in
            var manifest = PatchLibrary.Manifest(patches: currentPatches)
            let count = try library.restoreAll(bundleID: bundleID, containerPath: containerPath, manifest: &manifest)
            return (count, manifest.patches)
        }.value
        patches = result.patches
        return result.count
    }
}
