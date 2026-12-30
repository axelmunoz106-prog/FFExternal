//
//  PanelStore.swift
//  FF External
//
//  Estado del panel: fase de la conexión, funciones activadas y cuáles ya
//  quedaron aplicadas en el juego. Los cambios viajan por GameBridge hasta la
//  dylib inyectada en Free Fire (127.0.0.1:4711); el modo demo imita la misma
//  conversación sin juego para poder probar el panel en el simulador.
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
    @Published private(set) var gameName: String?
    @Published private(set) var isDemo = false

    let functions = PanelCatalog.functions

    private let defaults: UserDefaults
    private let bridge = GameBridge()
    private var demoTask: Task<Void, Never>?
    private static let storageKey = "panel.enabled.functions"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
        bridge.onEvent = { [weak self] event in
            Task { @MainActor in
                self?.handle(event)
            }
        }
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
        if !isDemo {
            bridge.start()
        }
    }

    /// Fuerza un nuevo intento de conexión con el juego.
    func retry() {
        guard !isDemo else {
            startDemo()
            return
        }
        bridge.stop()
        bridge.start()
    }

    /// Alterna entre el juego real y el modo demo local.
    func toggleDemo() {
        if isDemo {
            leaveDemo()
        } else {
            startDemo()
        }
    }

    func toggle(_ function: PanelFunction) {
        let id = function.id
        if enabled.contains(id) {
            enabled.remove(id)
            applied.remove(id)
            applying.remove(id)
        } else {
            enabled.insert(id)
            if phase == .active {
                applying.insert(id)
            }
        }
        persist()

        guard phase == .active else { return }
        if isDemo {
            scheduleDemoAck(id)
        } else {
            bridge.send(["t": "set", "id": id, "on": enabled.contains(id)])
        }
    }

    // MARK: - Eventos del juego

    private func handle(_ event: BridgeEvent) {
        switch event {
        case .connected(let game):
            guard phase != .active else { return }
            gameName = game
            phase = .injecting
            injectionProgress = 0
            Task { @MainActor in
                for step in 1...10 {
                    try? await Task.sleep(for: .milliseconds(55))
                    guard phase == .injecting else { return }
                    injectionProgress = Double(step) / 10
                }
                guard phase == .injecting else { return }
                phase = .active
                applied = enabled
                syncAll()
            }

        case .disconnected:
            gameName = nil
            if phase == .active || phase == .injecting {
                phase = .ready
            }
            applied = []
            applying = []

        case .state(let ids):
            let active = Set(ids)
            applied = enabled.intersection(active)
            applying.subtract(active)

        case .ack(let id, let on):
            applying.remove(id)
            if on && enabled.contains(id) {
                applied.insert(id)
            } else if !on {
                applied.remove(id)
            }
        }
    }

    private func syncAll() {
        for id in enabled {
            applying.insert(id)
            if !isDemo {
                bridge.send(["t": "set", "id": id, "on": true])
            }
        }
        if isDemo {
            for id in enabled {
                scheduleDemoAck(id)
            }
        }
    }

    // MARK: - Modo demo

    private func startDemo() {
        bridge.stop()
        demoTask?.cancel()
        isDemo = true
        gameName = nil
        applied = []
        applying = []
        phase = .ready

        demoTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard isDemo, phase == .ready else { return }
            gameName = "Free Fire (demo)"
            phase = .injecting
            injectionProgress = 0
            for step in 1...10 {
                try? await Task.sleep(for: .milliseconds(70))
                guard isDemo, phase == .injecting else { return }
                injectionProgress = Double(step) / 10
            }
            guard isDemo, phase == .injecting else { return }
            phase = .active
            applied = enabled
            for id in enabled {
                scheduleDemoAck(id)
            }
        }
    }

    private func leaveDemo() {
        demoTask?.cancel()
        demoTask = nil
        isDemo = false
        gameName = nil
        applied = []
        applying = []
        phase = .ready
        bridge.start()
    }

    private func scheduleDemoAck(_ id: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard isDemo, applying.contains(id), enabled.contains(id) else { return }
            applying.remove(id)
            applied.insert(id)
        }
    }

    private func persist() {
        defaults.set(Array(enabled), forKey: Self.storageKey)
    }
}
