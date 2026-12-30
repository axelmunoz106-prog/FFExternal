//
//  PanelStore.swift
//  FF External
//
//  Estado real del external para la pantalla principal: si cada juego está
//  abierto, qué carpeta quedó lista y cuántos parches hay activos. Se refresca
//  cada segundo mientras la app está abierta.
//

import Foundation
import Combine

@MainActor
final class PanelStore: ObservableObject {
    @Published private(set) var freeFireRunning = false
    @Published private(set) var freeFireMaxRunning = false
    @Published private(set) var containerGame: String?
    @Published private(set) var containerPath: String?
    @Published private(set) var activePatches = 0

    private let library: PatchLibrary
    private var monitor: Task<Void, Never>?

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FFExternal", isDirectory: true)
        library = PatchLibrary(root: base)
        refresh()
    }

    /// Empieza a mirar el estado cada segundo.
    func start() {
        monitor?.cancel()
        monitor = Task { @MainActor in
            while !Task.isCancelled {
                self.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func refresh() {
        freeFireRunning = GameProcess.isRunning(bundleID: GameContainer.games[0].id)
        freeFireMaxRunning = GameProcess.isRunning(bundleID: GameContainer.games[1].id)

        var foundGame: String?
        var foundPath: String?
        for game in GameContainer.games {
            if let path = GameContainer.cachedPath(for: game.id) {
                foundGame = game.name
                foundPath = path
                break
            }
        }
        containerGame = foundGame
        containerPath = foundPath

        activePatches = library.load().patches.count
    }
}
