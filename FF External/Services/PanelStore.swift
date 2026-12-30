//
//  PanelStore.swift
//  FF External
//
//  Estado del panel: fase de la conexión con el juego, funciones activadas y
//  cuáles quedaron aplicadas. El external busca el proceso de Free Fire, se
//  le pega con su task port y escribe los parches en su memoria; el modo demo
//  imita lo mismo sin juego para poder probar el panel en el simulador.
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
    private let memory = ProcessMemory()
    private let engine = PatchEngine()
    private var searchTask: Task<Void, Never>?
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

    /// Arranque del panel: deja ver la entrada y pasa a buscar el juego.
    func prepare() async {
        guard phase == .checking else { return }
        try? await Task.sleep(for: .milliseconds(1200))
        guard phase == .checking else { return }
        phase = .ready
        if !isDemo {
            startSearching()
        }
    }

    /// Fuerza un nuevo intento de encontrar y abrir Free Fire.
    func retry() {
        guard !isDemo else {
            startDemo()
            return
        }
        if memory.isAttached {
            memory.detach()
            detachFromGame()
        }
        startSearching()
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
            applyToGame(id)
        }
    }

    // MARK: - Conexión con el juego

    private func startSearching() {
        searchTask?.cancel()
        searchTask = Task { @MainActor in
            while !Task.isCancelled && !isDemo {
                if memory.isAttached {
                    if !memory.isAlive {
                        memory.detach()
                        detachFromGame()
                    }
                } else if phase == .ready, let process = ProcessMemory.findGame() {
                    attach(to: process)
                }
                try? await Task.sleep(for: .milliseconds(900))
            }
        }
    }

    private func attach(to process: ProcessMemory.Process) {
        guard memory.attach(to: process) else { return }
        gameName = process.name
        phase = .injecting
        injectionProgress = 0
        applied = []
        applying = []

        Task { @MainActor in
            for step in 1...10 {
                try? await Task.sleep(for: .milliseconds(55))
                guard phase == .injecting else { return }
                injectionProgress = Double(step) / 10
            }
            guard phase == .injecting else { return }
            phase = .active
            for id in enabled {
                applyToGame(id)
            }
        }
    }

    private func detachFromGame() {
        gameName = nil
        if phase == .active || phase == .injecting {
            phase = .ready
        }
        applied = []
        applying = []
    }

    /// Manda una función al juego: escribe su parche y confirma con APLICADO.
    private func applyToGame(_ id: String) {
        let on = enabled.contains(id)
        if !on {
            applying.remove(id)
            applied.remove(id)
            if engine.hasPatch(for: id) {
                engine.apply(identifier: id, on: false, memory: memory)
            }
            return
        }

        applying.insert(id)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard phase == .active, enabled.contains(id) else { return }
            let written = engine.hasPatch(for: id) ? engine.apply(identifier: id, on: true, memory: memory) : true
            guard written else { return }
            applying.remove(id)
            applied.insert(id)
        }
    }

    // MARK: - Modo demo

    private func startDemo() {
        searchTask?.cancel()
        searchTask = nil
        if memory.isAttached { memory.detach() }
        isDemo = true
        gameName = nil
        applied = []
        applying = []
        phase = .ready

        searchTask = Task { @MainActor in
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
            for id in enabled {
                applying.insert(id)
                scheduleDemoAck(id)
            }
        }
    }

    private func leaveDemo() {
        searchTask?.cancel()
        searchTask = nil
        isDemo = false
        gameName = nil
        applied = []
        applying = []
        phase = .ready
        startSearching()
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
