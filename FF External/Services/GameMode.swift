//
//  GameMode.swift
//  FF External
//
//  Elección del modo de juego antes del catálogo: Free Fire o Free Fire MAX y
//  si se juega con antena o sin antena. Se guarda para no volver a preguntar.
//

import Foundation
import Combine

struct GameMode: Codable, Equatable {
    let bundleID: String
    let antenna: Bool

    var gameName: String {
        bundleID.lowercased().contains("max") ? "Free Fire MAX" : "Free Fire"
    }

    var antennaText: String {
        antenna ? "CON ANTENA" : "SIN ANTENA"
    }
}

@MainActor
final class GameModeStore: ObservableObject {
    @Published private(set) var mode: GameMode?

    private let defaults: UserDefaults
    private static let bundleKey = "mode.bundleID"
    private static let antennaKey = "mode.antenna"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let bundleID = defaults.string(forKey: Self.bundleKey),
           defaults.object(forKey: Self.antennaKey) != nil {
            mode = GameMode(bundleID: bundleID, antenna: defaults.bool(forKey: Self.antennaKey))
        }
    }

    func save(_ mode: GameMode) {
        self.mode = mode
        defaults.set(mode.bundleID, forKey: Self.bundleKey)
        defaults.set(mode.antenna, forKey: Self.antennaKey)
    }
}
