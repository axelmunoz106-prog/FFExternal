//
//  CatalogService.swift
//  FF External
//
//  Catálogo de parches: las tarjetas salen de un JSON propio (Catalog.json en
//  la app, o la URL remota si está puesta) y cada una trae su enlace de
//  descarga, tamaño y hash SHA-256. Lo descargado se guarda en la app para
//  aplicarlo sin volver a bajar.
//

import Foundation
import CryptoKit
import Combine

enum CatalogCategory: String, Codable, CaseIterable {
    case aimbot
    case outfits
    case weapons
    case extras

    var title: String {
        switch self {
        case .aimbot: return "AIMBOT"
        case .outfits: return "TRAJES"
        case .weapons: return "ARMAS"
        case .extras: return "EXTRAS"
        }
    }

    var symbol: String {
        switch self {
        case .aimbot: return "scope"
        case .outfits: return "tshirt.fill"
        case .weapons: return "flame.fill"
        case .extras: return "shippingbox.fill"
        }
    }
}

struct CatalogItem: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let category: CatalogCategory
    /// CABEZA, PECHO, CUELLO o DRAG cuando la categoría es AIMBOT.
    let target: String?
    let bundleID: String
    let relativePath: String
    let fileName: String
    let size: Int
    let sha256: String
    let url: String?
    let bundledFile: String?
    let sample: Bool?
    /// Contraseña cuando la tarjeta es un paquete .3105/.3106 cifrado.
    let packagePassword: String?

    var isPackage: Bool { packagePassword != nil }

    var gameName: String {
        bundleID.lowercased().contains("max") ? "Free Fire MAX" : "Free Fire"
    }

    /// En AIMBOT dice si el parche es de la variante con antena.
    let antenna: Bool?

    var needsAntenna: Bool { antenna ?? false }

    var isSample: Bool { sample ?? false }

    var sourceURL: URL? {
        url.flatMap { URL(string: $0) }
    }

    /// Tarjetas del catálogo que corresponden al modo elegido: el mismo juego
    /// y, en AIMBOT, la variante con o sin antena.
    static func filter(_ items: [CatalogItem], category: CatalogCategory, mode: GameMode) -> [CatalogItem] {
        items.filter { item in
            guard item.category == category, item.bundleID == mode.bundleID else { return false }
            guard category == .aimbot else { return true }
            return item.needsAntenna == mode.antenna
        }
    }
}

struct CatalogDocument: Codable {
    let version: Int
    let items: [CatalogItem]
}

enum CatalogError: LocalizedError {
    case noSource
    case badResponse(Int)
    case network(String)
    case sizeMismatch(expected: Int, actual: Int)
    case hashMismatch
    case storage(String)

    var errorDescription: String? {
        switch self {
        case .noSource:
            return "Esta tarjeta no tiene enlace de descarga."
        case .badResponse(let code):
            return code > 0 ? "El servidor respondió \(code)." : "El servidor no respondió."
        case .network(let reason):
            return "Fallo de red: \(reason)"
        case .sizeMismatch(let expected, let actual):
            return "El archivo pesa \(actual) bytes y el catálogo dice \(expected)."
        case .hashMismatch:
            return "El hash SHA-256 del archivo no coincide con el del catálogo."
        case .storage(let reason):
            return "No se pudo guardar el archivo: \(reason)"
        }
    }
}

enum CatalogSource {
    /// Catálogo propio publicado en internet: el Catalog.json del repositorio.
    /// Si no se puede leer, la app usa la última copia guardada o el que trae
    /// dentro.
    static let remoteURL: URL? = URL(string: "https://raw.githubusercontent.com/axelmunoz106-prog/FFExternal/main/catalog/Catalog.json")
    static let resourceName = "Catalog"
}

struct DownloadedFile: Codable, Hashable {
    let fileName: String
    let size: Int
    let sha256: String
    let savedAt: Date
}

enum DownloadState: Equatable {
    case notDownloaded
    case downloading
    case downloaded(DownloadedFile)
    case failed(String)
}

@MainActor
final class CatalogService: ObservableObject {
    @Published private(set) var items: [CatalogItem] = []
    @Published private(set) var states: [String: DownloadState] = [:]
    @Published private(set) var loadError: String?
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var isRefreshing = false
    @Published private(set) var refreshMessage: String?

    private let storage: URL
    private let indexURL: URL
    private let remoteCacheURL: URL
    private let metaURL: URL

    private struct RemoteMeta: Codable {
        let updatedAt: Date
    }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FFExternal/Catalog", isDirectory: true)
        storage = base
        indexURL = base.appendingPathComponent("index.json")
        remoteCacheURL = base.appendingPathComponent("remote-catalog.json")
        metaURL = base.appendingPathComponent("remote-meta.json")
        loadIndex()
        loadMeta()
        if !loadCachedCatalog() {
            loadBundledCatalog()
        }
    }

    // MARK: - Catálogo

    func items(in category: CatalogCategory) -> [CatalogItem] {
        items.filter { $0.category == category }
    }

    /// Tarjetas del catálogo que corresponden al modo elegido: el juego
    /// seleccionado y, en AIMBOT, la variante con o sin antena.
    func items(in category: CatalogCategory, mode: GameMode) -> [CatalogItem] {
        CatalogItem.filter(items, category: category, mode: mode)
    }

    func state(for item: CatalogItem) -> DownloadState {
        states[item.id] ?? .notDownloaded
    }

    func localURL(for item: CatalogItem) -> URL? {
        guard case .downloaded(let file) = state(for: item) else { return nil }
        return storage.appendingPathComponent(item.id, isDirectory: true).appendingPathComponent(file.fileName)
    }

    /// Relee el catálogo publicado en internet. Si no se puede, se queda con la
    /// última copia guardada (o con el que trae la app) y lo avisa.
    func refresh() async {
        guard let remote = CatalogSource.remoteURL, !isRefreshing else { return }
        isRefreshing = true
        refreshMessage = nil
        defer { isRefreshing = false }

        do {
            var request = URLRequest(url: remote)
            request.timeoutInterval = 20
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (tempURL, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw CatalogError.badResponse(http.statusCode)
            }
            let data = try Data(contentsOf: tempURL)
            let document = try JSONDecoder().decode(CatalogDocument.self, from: data)

            items = document.items
            loadError = nil
            lastUpdated = Date()
            saveRemoteCache(data)
            saveMeta()
        } catch {
            refreshMessage = "No se pudo leer el catálogo en internet: se usa la última copia guardada."
        }
    }

    // MARK: - Copia local del catálogo

    private func loadCachedCatalog() -> Bool {
        guard let data = try? Data(contentsOf: remoteCacheURL),
              let document = try? JSONDecoder().decode(CatalogDocument.self, from: data) else {
            return false
        }
        items = document.items
        return true
    }

    private func saveRemoteCache(_ data: Data) {
        do {
            try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
            try data.write(to: remoteCacheURL, options: .atomic)
        } catch {
            refreshMessage = "No se pudo guardar la copia del catálogo: \(error.localizedDescription)"
        }
    }

    private func loadMeta() {
        guard let data = try? Data(contentsOf: metaURL),
              let meta = try? JSONDecoder().decode(RemoteMeta.self, from: data) else { return }
        lastUpdated = meta.updatedAt
    }

    private func saveMeta() {
        guard let lastUpdated else { return }
        do {
            try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
            try JSONEncoder().encode(RemoteMeta(updatedAt: lastUpdated)).write(to: metaURL, options: .atomic)
        } catch {
            // La fecha es solo informativa: si no se puede anotar, el catálogo igual quedó guardado.
        }
    }

    private func loadBundledCatalog() {
        guard let url = Bundle.main.url(forResource: CatalogSource.resourceName, withExtension: "json") else {
            loadError = "La app no trae Catalog.json."
            return
        }
        do {
            let document = try JSONDecoder().decode(CatalogDocument.self, from: Data(contentsOf: url))
            items = document.items
        } catch {
            loadError = "El catálogo de la app está mal formado."
        }
    }

    // MARK: - Descarga

    func download(_ item: CatalogItem) async {
        if case .downloading = state(for: item) { return }
        states[item.id] = .downloading

        do {
            let data = try await Self.fetch(item)
            guard data.count == item.size else {
                throw CatalogError.sizeMismatch(expected: item.size, actual: data.count)
            }
            let digest = Self.sha256(data)
            guard digest.caseInsensitiveCompare(item.sha256) == .orderedSame else {
                throw CatalogError.hashMismatch
            }

            let directory = storage.appendingPathComponent(item.id, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: directory.appendingPathComponent(item.fileName), options: .atomic)
            } catch {
                throw CatalogError.storage(error.localizedDescription)
            }

            let file = DownloadedFile(fileName: item.fileName, size: data.count, sha256: digest, savedAt: Date())
            states[item.id] = .downloaded(file)
            saveIndex()
        } catch {
            states[item.id] = .failed(message(for: error))
        }
    }

    func deleteDownload(_ item: CatalogItem) {
        let directory = storage.appendingPathComponent(item.id, isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        states[item.id] = .notDownloaded
        saveIndex()
    }

    private nonisolated static func fetch(_ item: CatalogItem) async throws -> Data {
        if let url = item.sourceURL {
            var request = URLRequest(url: url)
            request.timeoutInterval = 90
            request.cachePolicy = .reloadIgnoringLocalCacheData
            do {
                let (tempURL, response) = try await URLSession.shared.download(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    throw CatalogError.badResponse(http.statusCode)
                }
                return try Data(contentsOf: tempURL)
            } catch let error as CatalogError {
                throw error
            } catch {
                throw CatalogError.network(error.localizedDescription)
            }
        }

        if let name = item.bundledFile, let url = Bundle.main.url(forResource: name, withExtension: nil) {
            return try Data(contentsOf: url)
        }

        throw CatalogError.noSource
    }

    private nonisolated static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func message(for error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }

    // MARK: - Índice de lo guardado

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode([String: DownloadedFile].self, from: data) else {
            return
        }
        for (itemID, file) in saved {
            let fileURL = storage.appendingPathComponent(itemID, isDirectory: true).appendingPathComponent(file.fileName)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                states[itemID] = .downloaded(file)
            }
        }
    }

    private func saveIndex() {
        var saved: [String: DownloadedFile] = [:]
        for (itemID, state) in states {
            if case .downloaded(let file) = state {
                saved[itemID] = file
            }
        }
        do {
            try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(saved).write(to: indexURL, options: .atomic)
        } catch {
            loadError = "No se pudo anotar lo descargado: \(error.localizedDescription)"
        }
    }
}
