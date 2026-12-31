//
//  InjectorService.swift
//  FF External
//
//  AIMBODY: nuestro propio inyector. La lista de mods sale de un JSON del
//  repositorio (aimbody/config.json) con el archivo de cada juego, su ruta
//  dentro del contenedor y su SHA-256. Al activar un mod se baja el archivo
//  (si no estaba guardado), se guarda el original y se escribe en la carpeta
//  del juego; al apagarlo se deja el juego como estaba.
//

import Foundation
import CryptoKit
import Combine

struct InjectorFile: Codable, Hashable {
    /// "freefire" o "max".
    let game: String
    /// Ruta relativa al contenedor del juego, p. ej. "Documents/contentcache/…".
    let path: String
    let url: String
    let size: Int?
    let sha256: String?
}

struct InjectorMod: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let desc: String
    let files: [InjectorFile]

    func files(for game: InjectorGame) -> [InjectorFile] {
        files.filter { $0.game == game.rawValue }
    }
}

struct InjectorDocument: Codable {
    let version: Int
    let mods: [InjectorMod]
}

enum InjectorGame: String, CaseIterable, Identifiable {
    case freeFire = "freefire"
    case freeFireMax = "max"

    var id: String { rawValue }

    var bundleID: String {
        self == .freeFire ? "com.dts.freefireth" : "com.dts.freefiremax"
    }

    var title: String {
        self == .freeFire ? "FREE FIRE" : "FREE FIRE MAX"
    }

    var gameName: String {
        self == .freeFire ? "Free Fire" : "Free Fire MAX"
    }
}

enum InjectorSource {
    static let remoteURL: URL? = URL(string: "https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/aimbody/config.json")
    static let resourceName = "InjectorConfig"
}

enum InjectorError: LocalizedError {
    case noContainer(String)
    case gameRunning(String)
    case network(String)
    case badResponse(Int)
    case sizeMismatch(expected: Int, actual: Int)
    case hashMismatch
    case invalidPath
    case conflict(String)
    case storage(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .noContainer(let reason):
            return "No se pudo abrir la carpeta del juego. Entra primero en CARPETA y busca el juego. (\(reason))"
        case .gameRunning(let name):
            return "Cierra \(name) antes de activar o quitar un mod."
        case .network(let reason):
            return "Fallo de red al bajar el mod: \(reason)"
        case .badResponse(let code):
            return code > 0 ? "El servidor respondió \(code)." : "El servidor no respondió."
        case .sizeMismatch(let expected, let actual):
            return "El archivo pesa \(actual) bytes y el mod dice \(expected)."
        case .hashMismatch:
            return "El hash SHA-256 del archivo no coincide con el del mod."
        case .invalidPath:
            return "La ruta del archivo del juego no es válida."
        case .conflict(let owner):
            return "Ese archivo lo usa «\(owner)». Apágalo primero."
        case .storage(let reason):
            return "No se pudo guardar el archivo: \(reason)"
        case .writeFailed(let reason):
            return "No se pudo escribir en la carpeta del juego: \(reason)"
        }
    }
}

struct InstalledInjectorFile: Codable, Hashable {
    let path: String
    /// nil cuando el archivo no existía en el juego y lo creamos nosotros.
    let backupName: String?
}

struct InstalledInjectorMod: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let game: String
    let bundleID: String
    let files: [InstalledInjectorFile]
}

struct InjectorManifest: Codable {
    var mods: [InstalledInjectorMod] = []
}

struct InjectorLibrary {
    let root: URL

    var manifestURL: URL { root.appendingPathComponent("mods.json") }
    var backupsURL: URL { root.appendingPathComponent("backups", isDirectory: true) }
    var filesURL: URL { root.appendingPathComponent("files", isDirectory: true) }

    func load() -> InjectorManifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(InjectorManifest.self, from: data) else {
            return InjectorManifest()
        }
        return manifest
    }

    func save(_ manifest: InjectorManifest) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)
    }

    // MARK: - Poner y quitar

    func apply(mod: InjectorMod,
               game: InjectorGame,
               containerPath: String,
               payloads: [String: Data],
               manifest: inout InjectorManifest) throws -> InstalledInjectorMod {
        if GameProcess.isRunning(bundleID: game.bundleID) {
            throw InjectorError.gameRunning(game.gameName)
        }

        var prepared: [(path: String, data: Data)] = []
        for file in mod.files(for: game) {
            let path = try Self.normalized(file.path)
            guard let data = payloads[file.path], !data.isEmpty else { throw InjectorError.writeFailed("sin archivo para \(path)") }
            if let owner = manifest.mods.first(where: { $0.bundleID == game.bundleID && $0.files.contains { $0.path == path } }) {
                throw InjectorError.conflict(owner.name)
            }
            prepared.append((path, data))
        }
        guard !prepared.isEmpty else { throw InjectorError.invalidPath }

        let handle = Self.openAccess(containerPath)
        defer { Self.closeAccess(handle) }

        let fm = FileManager.default
        let patchID = UUID().uuidString
        var backups: [URL] = []
        var originals: [(Int, Data)] = []
        do {
            try fm.createDirectory(at: backupsURL, withIntermediateDirectories: true)
            for (index, item) in prepared.enumerated() {
                let target = URL(fileURLWithPath: containerPath).appendingPathComponent(item.path)
                guard fm.fileExists(atPath: target.path) else { continue }
                let original = try Data(contentsOf: target)
                let backup = backupsURL.appendingPathComponent("\(patchID)-\(index).bak")
                try original.write(to: backup, options: .atomic)
                backups.append(backup)
                originals.append((index, original))
            }
        } catch {
            backups.forEach { try? fm.removeItem(at: $0) }
            throw InjectorError.storage(error.localizedDescription)
        }

        let installedFiles = prepared.enumerated().map { index, item in
            InstalledInjectorFile(path: item.path,
                                  backupName: originals.contains { $0.0 == index } ? "\(patchID)-\(index).bak" : nil)
        }
        var written: [Int] = []
        do {
            for (index, item) in prepared.enumerated() {
                let target = URL(fileURLWithPath: containerPath).appendingPathComponent(item.path)
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try item.data.write(to: target, options: .atomic)
                written.append(index)
            }
        } catch {
            for index in written {
                let target = URL(fileURLWithPath: containerPath).appendingPathComponent(prepared[index].path)
                if let original = originals.first(where: { $0.0 == index })?.1 {
                    try? original.write(to: target, options: .atomic)
                } else {
                    try? fm.removeItem(at: target)
                }
            }
            backups.forEach { try? fm.removeItem(at: $0) }
            throw InjectorError.writeFailed(error.localizedDescription)
        }

        let record = InstalledInjectorMod(id: mod.id,
                                          name: mod.name,
                                          game: game.rawValue,
                                          bundleID: game.bundleID,
                                          files: installedFiles)
        manifest.mods.append(record)
        do {
            try save(manifest)
        } catch {
            for (index, item) in prepared.enumerated() {
                let target = URL(fileURLWithPath: containerPath).appendingPathComponent(item.path)
                if let original = originals.first(where: { $0.0 == index })?.1 {
                    try? original.write(to: target, options: .atomic)
                } else {
                    try? fm.removeItem(at: target)
                }
            }
            backups.forEach { try? fm.removeItem(at: $0) }
            manifest.mods.removeAll { $0.id == record.id && $0.game == record.game }
            throw InjectorError.storage(error.localizedDescription)
        }
        return record
    }

    func remove(modID: String, game: InjectorGame, containerPath: String, manifest: inout InjectorManifest) throws {
        guard let index = manifest.mods.firstIndex(where: { $0.id == modID && $0.game == game.rawValue }) else { return }
        let mod = manifest.mods[index]

        if GameProcess.isRunning(bundleID: mod.bundleID) {
            throw InjectorError.gameRunning(game.gameName)
        }

        let handle = Self.openAccess(containerPath)
        defer { Self.closeAccess(handle) }

        let fm = FileManager.default
        for file in mod.files {
            let target = URL(fileURLWithPath: containerPath).appendingPathComponent(file.path)
            do {
                if let backupName = file.backupName {
                    let backup = backupsURL.appendingPathComponent(backupName)
                    guard fm.fileExists(atPath: backup.path) else { throw InjectorError.storage("falta el respaldo de \(file.path)") }
                    let original = try Data(contentsOf: backup)
                    try original.write(to: target, options: .atomic)
                    try? fm.removeItem(at: backup)
                } else if fm.fileExists(atPath: target.path) {
                    try fm.removeItem(at: target)
                }
            } catch let error as InjectorError {
                try? save(manifest)
                throw error
            } catch {
                try? save(manifest)
                throw InjectorError.writeFailed(error.localizedDescription)
            }
        }

        manifest.mods.remove(at: index)
        try save(manifest)
    }

    // MARK: - Ayudas

    private static func openAccess(_ containerPath: String) -> Int64? {
        let handle = WorseQuery.consume(path: containerPath, group: AppGroups.current, writable: true)
        if handle >= 0 { return handle }
        if FileManager.default.isReadableFile(atPath: containerPath) { return nil }
        return nil
    }

    private static func closeAccess(_ handle: Int64?) {
        if let handle {
            WorseQuery.release(handle)
        }
    }

    /// Ruta relativa limpia: sin barra inicial, sin "." ni "..".
    static func normalized(_ path: String) throws -> String {
        var value = path.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasPrefix("/") { value.removeFirst() }
        let parts = value.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard !parts.isEmpty, !parts.contains(".."), !parts.contains(".") else {
            throw InjectorError.invalidPath
        }
        return parts.joined(separator: "/")
    }
}

@MainActor
final class InjectorStore: ObservableObject {
    @Published private(set) var mods: [InjectorMod] = []
    @Published private(set) var installed: [InstalledInjectorMod] = []
    @Published private(set) var busy: Set<String> = []
    @Published private(set) var failures: [String: String] = [:]
    @Published private(set) var status: String?
    @Published private(set) var loadMessage: String?
    @Published private(set) var isRefreshing = false
    @Published var game: InjectorGame {
        didSet { UserDefaults.standard.set(game.rawValue, forKey: Self.gameKey) }
    }

    private let library: InjectorLibrary
    private let configCacheURL: URL
    private static let gameKey = "injector.game"

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FFExternal/Injector", isDirectory: true)
        library = InjectorLibrary(root: base)
        configCacheURL = base.appendingPathComponent("config.json")
        let saved = UserDefaults.standard.string(forKey: Self.gameKey).flatMap(InjectorGame.init(rawValue:))
        game = saved ?? .freeFire
        installed = library.load().mods
        loadLocalConfig()
    }

    // MARK: - Lista de mods

    func mods(for game: InjectorGame) -> [InjectorMod] {
        mods.filter { !$0.files(for: game).isEmpty }
    }

    func isInstalled(_ mod: InjectorMod) -> Bool {
        installed.contains { $0.id == mod.id && $0.game == game.rawValue }
    }

    func isBusy(_ mod: InjectorMod) -> Bool {
        busy.contains(mod.id)
    }

    func failure(for mod: InjectorMod) -> String? {
        failures[mod.id]
    }

    /// Relee la lista publicada en internet; si falla se queda con la copia guardada o la de la app.
    func refresh() async {
        guard let remote = InjectorSource.remoteURL, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            var request = URLRequest(url: remote)
            request.timeoutInterval = 20
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (tempURL, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw InjectorError.badResponse(http.statusCode)
            }
            let data = try Data(contentsOf: tempURL)
            let document = try JSONDecoder().decode(InjectorDocument.self, from: data)
            mods = document.mods
            loadMessage = nil
            try? FileManager.default.createDirectory(at: configCacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: configCacheURL, options: .atomic)
        } catch {
            loadMessage = "No se pudo leer la lista en internet: se usa la última copia guardada."
        }
    }

    private func loadLocalConfig() {
        if let data = try? Data(contentsOf: configCacheURL),
           let document = try? JSONDecoder().decode(InjectorDocument.self, from: data) {
            mods = document.mods
            return
        }
        guard let url = Bundle.main.url(forResource: InjectorSource.resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let document = try? JSONDecoder().decode(InjectorDocument.self, from: data) else {
            loadMessage = "La app no trae la lista de mods."
            return
        }
        mods = document.mods
    }

    // MARK: - Activar y quitar

    func toggle(_ mod: InjectorMod) async {
        guard !busy.contains(mod.id) else { return }
        busy.insert(mod.id)
        failures[mod.id] = nil
        status = nil
        defer { busy.remove(mod.id) }

        do {
            let container = try await containerPath(for: game)
            if isInstalled(mod) {
                try await remove(mod, containerPath: container)
                status = "«\(mod.name)» desactivado: \(game.gameName) quedó como estaba."
            } else {
                try await install(mod, containerPath: container)
                status = "«\(mod.name)» activado en \(game.gameName)."
            }
        } catch {
            failures[mod.id] = message(for: error)
        }
    }

    private func install(_ mod: InjectorMod, containerPath: String) async throws {
        let files = mod.files(for: game)
        guard !files.isEmpty else { throw InjectorError.invalidPath }
        if GameProcess.isRunning(bundleID: game.bundleID) {
            throw InjectorError.gameRunning(game.gameName)
        }

        var payloads: [String: Data] = [:]
        for file in files {
            payloads[file.path] = try await payload(for: file)
        }

        let library = self.library
        let current = installed
        let targetGame = game
        let updated = try await Task.detached(priority: .userInitiated) { () -> [InstalledInjectorMod] in
            var manifest = InjectorManifest(mods: current)
            _ = try library.apply(mod: mod,
                                  game: targetGame,
                                  containerPath: containerPath,
                                  payloads: payloads,
                                  manifest: &manifest)
            return manifest.mods
        }.value
        installed = updated
    }

    private func remove(_ mod: InjectorMod, containerPath: String) async throws {
        let library = self.library
        let current = installed
        let targetGame = game
        let updated = try await Task.detached(priority: .userInitiated) { () -> [InstalledInjectorMod] in
            var manifest = InjectorManifest(mods: current)
            try library.remove(modID: mod.id, game: targetGame, containerPath: containerPath, manifest: &manifest)
            return manifest.mods
        }.value
        installed = updated
    }

    // MARK: - Archivos y carpeta del juego

    private func payload(for file: InjectorFile) async throws -> Data {
        let name = URL(string: file.url)?.lastPathComponent ?? "mod.bin"
        let cached = library.filesURL.appendingPathComponent(name)
        if let data = try? Data(contentsOf: cached), matches(data, file) {
            return data
        }

        guard let url = URL(string: file.url) else { throw InjectorError.network("enlace inválido") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 90
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let data: Data
        do {
            let (tempURL, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw InjectorError.badResponse(http.statusCode)
            }
            data = try Data(contentsOf: tempURL)
        } catch let error as InjectorError {
            throw error
        } catch {
            throw InjectorError.network(error.localizedDescription)
        }

        if let size = file.size, data.count != size {
            throw InjectorError.sizeMismatch(expected: size, actual: data.count)
        }
        if let hash = file.sha256, Self.sha256(data).caseInsensitiveCompare(hash) != .orderedSame {
            throw InjectorError.hashMismatch
        }
        do {
            try FileManager.default.createDirectory(at: library.filesURL, withIntermediateDirectories: true)
            try data.write(to: cached, options: .atomic)
        } catch {
            // Si no se puede guardar, el mod igual se aplica con lo que se bajó.
        }
        return data
    }

    private func matches(_ data: Data, _ file: InjectorFile) -> Bool {
        if let size = file.size, data.count != size { return false }
        if let hash = file.sha256, Self.sha256(data).caseInsensitiveCompare(hash) != .orderedSame { return false }
        return true
    }

    private func containerPath(for game: InjectorGame) async throws -> String {
        if let path = GameContainer.cachedPath(for: game.bundleID) { return path }
        let bundleID = game.bundleID
        let state = await Task.detached(priority: .userInitiated) {
            GameContainer.findContainer(bundleID: bundleID)
        }.value
        if case .found(let path) = state { return path }
        if case .failed(let reason) = state { throw InjectorError.noContainer(reason) }
        throw InjectorError.noContainer("no se encontró")
    }

    private func message(for error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }

    private nonisolated static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
