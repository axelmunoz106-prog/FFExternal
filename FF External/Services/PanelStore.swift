//
//  PanelStore.swift
//  FF External
//
//  Estado del panel: fase de la conexión, funciones activadas y cuáles ya
//  quedaron aplicadas en el juego.
//
//  El envío al juego es simulado por ahora. Cuando conectemos el puente real
//  (la dylib inyectada en Free Fire) sólo cambia la forma de mandar el cambio;
//  el estado y las vistas quedan igual.
//

import Foundation
import Combine

enum PanelPhase {
    case checking
    case ready
    case injecting
    case active
}

enum ApplyState {
    case idle
    case applying
    case applied
}

@MainActor
final class PanelStore: ObservableObject {
    @Published private(set) var phase: PanelPhase = .checking
    @Published private(set) var enabled: Set<String> = []
    @Published private(set) var applied: Set<String> = []
    @Published private(set) var applying: Set<String> = []
    @Published private(set) var injectionProgress: Double = 0

    let functions = PanelCatalog.functions

    private let defaults: UserDefaults
    private static let storageKey = "panel.enabled.functions"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
    }

    func state(for function: PanelFunction) -> ApplyState {
        if applying.contains(function.id) { return .applying }
        if applied.contains(function.id) { return .applied }
        return .idle
    }

    /// Comprueba el acceso antes de abrir el panel ("VERIFICANDO LOGIN").
    func verifyLogin() async {
        guard phase == .checking else { return }
        try? await Task.sleep(for: .seconds(1.8))
        guard phase == .checking else { return }
        phase = .ready
    }

    func toggle(_ function: PanelFunction) {
        if enabled.contains(function.id) {
            enabled.remove(function.id)
            applied.remove(function.id)
            applying.remove(function.id)
        } else {
            enabled.insert(function.id)
            if phase == .active {
                apply(function)
            }
        }
        persist()
    }

    /// Inyecta el panel en el juego, con la barra de progreso de "INJETANDO".
    func inject() async {
        guard phase == .ready else { return }
        phase = .injecting
        injectionProgress = 0
        for step in 1...24 {
            try? await Task.sleep(for: .milliseconds(90))
            injectionProgress = Double(step) / 24
        }
        applied = enabled
        applying = []
        phase = .active
    }

    private func apply(_ function: PanelFunction) {
        applying.insert(function.id)
        applied.remove(function.id)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            guard applying.contains(function.id), enabled.contains(function.id) else { return }
            applying.remove(function.id)
            applied.insert(function.id)
        }
    }

    private func persist() {
        defaults.set(Array(enabled), forKey: Self.storageKey)
    }
}
