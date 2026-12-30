//
//  GameContainer.swift
//  FF External
//
//  Encuentra y abre la carpeta de datos de Free Fire / Free Fire MAX con el
//  escape worse_query. La app no toca el juego: lo que hace es pedirle al
//  sistema permiso sobre la carpeta del contenedor del juego.
//

import Foundation
import Combine

@MainActor
final class GameContainer: ObservableObject {
    struct Game: Identifiable, Hashable {
        let id: String
        let name: String
    }

    enum State: Equatable {
        case unknown
        case searching
        case found(path: String)
        case failed(String)
    }

    static let games: [Game] = [
        Game(id: "com.dts.freefireth", name: "Free Fire"),
        Game(id: "com.dts.freefiremax", name: "Free Fire MAX"),
    ]

    /// El mismo App Group que va en los entitlements (group.<bundle id>).
    nonisolated static let appGroup = "group.com.ffexternal.app"
    nonisolated static let containersRoot = "/var/mobile/Containers/Data/Application"
    nonisolated static let gameDataFolder = "Documents/contentcache"

    @Published private(set) var states: [String: State] = [:]
    @Published private(set) var dataReady: [String: Bool] = [:]

    func state(for game: Game) -> State {
        states[game.id] ?? .unknown
    }

    /// Ruta ya encontrada antes (la de la pantalla CARPETA DEL JUEGO).
    nonisolated static func cachedPath(for bundleID: String) -> String? {
        guard let path = UserDefaults.standard.string(forKey: "container.\(bundleID)"),
              FileManager.default.fileExists(atPath: path) else { return nil }
        return path
    }

    func hasGameData(_ game: Game) -> Bool {
        dataReady[game.id] ?? false
    }

    /// Busca la carpeta del juego y comprueba que tenga los datos del juego.
    func locate(_ game: Game) async {
        if case .searching = state(for: game) { return }
        states[game.id] = .searching
        dataReady[game.id] = false

        let bundleID = game.id
        let result = await Task.detached(priority: .userInitiated) { () -> State in
            GameContainer.findContainer(bundleID: bundleID)
        }.value

        states[game.id] = result
        if case .found(let path) = result {
            let hasData = await Task.detached(priority: .userInitiated) {
                GameContainer.probeGameData(path: path, bundleID: bundleID)
            }.value
            dataReady[game.id] = hasData
        }
    }

    // MARK: - Trabajo fuera del hilo principal

    nonisolated static func findContainer(bundleID: String) -> State {
        let defaults = UserDefaults.standard
        let cacheKey = "container.\(bundleID)"
        let group = AppGroups.current

        if let cached = defaults.string(forKey: cacheKey), FileManager.default.fileExists(atPath: cached),
           containerMatches(path: cached, bundleID: bundleID) {
            return .found(path: cached)
        }
        defaults.removeObject(forKey: cacheKey)

        guard AppGroups.isAvailable else {
            return .failed("La firma no trae el App Group \(appGroup). Hay que firmar con un App ID explícito que lo incluya (mira la GUÍA DE FIRMA).")
        }

        var notes: [String] = ["grupo \(group)"]

        // Camino rápido, el mismo del external de referencia: pedir permiso
        // sobre la carpeta que contiene todas las apps y leer el bundle id de
        // cada contenedor en su metadata. Si no se puede, se busca por inodos.
        for parent in ["/private/var/mobile/Containers/Data/Application", "/var/mobile/Containers/Data/Application"] {
            let handle = WorseQuery.consume(path: parent, group: group)
            if handle < 0 {
                notes.append("padre: \(WorseQuery.errorName(for: handle)) [\(WorseQuery.lastDetail)]")
                continue
            }
            let fm = FileManager.default
            guard let children = try? fm.contentsOfDirectory(atPath: parent) else {
                WorseQuery.release(handle)
                notes.append("padre: sin permiso de lista")
                continue
            }
            var matched: String?
            for name in children {
                let path = parent + "/" + name
                var isDirectory: ObjCBool = false
                guard fm.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
                let metadata = path + "/.com.apple.mobile_container_manager.metadata.plist"
                guard let data = fm.contents(atPath: metadata),
                      let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                      let identifier = plist["MCMMetadataIdentifier"] as? String else { continue }
                if identifier == bundleID {
                    matched = path
                    break
                }
            }
            WorseQuery.release(handle)
            if let matched {
                defaults.set(matched, forKey: cacheKey)
                return .found(path: matched)
            }
            notes.append("lista de \(children.count) sin \(bundleID)")
        }

        let maxInode = min(WorseQuery.baselineInode(), 500_000)
        let candidates = WorseQuery.leakPaths(under: containersRoot, maxInode: maxInode)
        if candidates.isEmpty {
            return .failed("No se pudo entrar a la carpeta del juego (\(notes.joined(separator: " · ")) · inodos hasta \(maxInode): 0).")
        }

        var opened = 0
        var lastError: Int64 = 0
        for path in candidates {
            let handle = WorseQuery.consume(path: path, group: group)
            if handle < 0 {
                lastError = handle
                continue
            }
            opened += 1
            let identifier = identifier(atPath: path)
            WorseQuery.release(handle)
            if identifier == bundleID {
                defaults.set(path, forKey: cacheKey)
                return .found(path: path)
            }
        }

        if opened == 0 {
            return .failed("El escape no dio permiso (\(WorseQuery.errorName(for: lastError)) [\(WorseQuery.lastDetail)]; \(notes.joined(separator: " · "))). Funciona en iOS 26.0 – 27.2.")
        }
        return .failed("No se encontró la carpeta de este juego. Ábrelo una vez y vuelve a intentar (\(notes.joined(separator: " · "))).")
    }

    /// Bundle id dueño de una carpeta de contenedor: por xattr o por su
    /// metadata (`.com.apple.mobile_container_manager.metadata.plist`).
    nonisolated static func identifier(atPath path: String) -> String? {
        if let identifier = WorseQuery.containerIdentifier(atPath: path) {
            return identifier
        }
        let metadata = path + "/.com.apple.mobile_container_manager.metadata.plist"
        guard let data = FileManager.default.contents(atPath: metadata),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        return plist["MCMMetadataIdentifier"] as? String
    }

    /// Pide permiso sobre la carpeta que contiene los contenedores de las apps
    /// y busca la del juego leyendo la metadata de cada una.
    private nonisolated static func findContainerByListing(bundleID: String) -> String? { return nil }

    /// La ruta guardada sigue siendo del mismo juego (no se recicló el contenedor).
    nonisolated static func containerMatches(path: String, bundleID: String) -> Bool {
        let handle = WorseQuery.consume(path: path, group: AppGroups.current)
        guard handle >= 0 else {
            return false
        }
        defer { WorseQuery.release(handle) }
        return identifier(atPath: path) == bundleID
    }

    /// Abre la carpeta con el escape y mira si ya tiene los datos del juego.
    nonisolated static func probeGameData(path: String, bundleID: String) -> Bool {
        let handle = WorseQuery.consume(path: path, group: AppGroups.current)
        guard handle >= 0 else { return false }
        defer { WorseQuery.release(handle) }

        guard identifier(atPath: path) == bundleID else { return false }
        return FileManager.default.fileExists(atPath: path + "/" + gameDataFolder)
    }
}
