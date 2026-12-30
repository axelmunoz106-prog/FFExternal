//
//  GameBridge.swift
//  FF External
//
//  Canal con la dylib FFExternalPatch.dylib que va inyectada en Free Fire.
//  La dylib abre un servidor TCP en 127.0.0.1:4711 dentro del juego; el panel
//  se conecta, manda las funciones activas y recibe el estado real.
//  Protocolo: una línea JSON por mensaje (ver docs/protocol.md).
//

import Foundation
import Network

enum BridgeEvent {
    case connected(game: String)
    case disconnected
    case state([String])
    case ack(id: String, on: Bool)
}

final class GameBridge {
    static let defaultPort: UInt16 = 4711

    var onEvent: ((BridgeEvent) -> Void)?

    private let queue = DispatchQueue(label: "ffexternal.bridge")
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private var connection: NWConnection?
    private var buffer = Data()
    private var running = false

    init(host: String = "127.0.0.1", port: UInt16 = GameBridge.defaultPort) {
        self.host = NWEndpoint.Host(host)
        self.port = NWEndpoint.Port(rawValue: port) ?? NWEndpoint.Port(rawValue: GameBridge.defaultPort)!
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.running else { return }
            self.running = true
            self.connect()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.running = false
            self.connection?.cancel()
            self.connection = nil
            self.buffer.removeAll()
        }
    }

    func send(_ object: [String: Any]) {
        queue.async { [weak self] in
            self?.write(object)
        }
    }

    // MARK: - Conexión

    private func connect() {
        connection?.cancel()
        buffer.removeAll()

        let connection = NWConnection(host: host, port: port, using: .tcp)
        self.connection = connection

        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, self.connection === connection else { return }
            switch state {
            case .ready:
                self.write(["t": "hello", "v": 1, "app": "panel"])
                self.receive(on: connection)
            case .failed:
                connection.cancel()
                self.scheduleReconnect()
            case .waiting:
                connection.cancel()
                self.scheduleReconnect()
            case .cancelled:
                self.scheduleReconnect()
            case .setup, .preparing:
                break
            @unknown default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func scheduleReconnect() {
        guard running else { return }
        connection = nil
        queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.running, self.connection == nil else { return }
            self.connect()
        }
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self, weak connection] data, _, isComplete, error in
            guard let self, let connection, self.connection === connection else { return }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                self.drain()
            }
            if isComplete || error != nil {
                connection.cancel()
                return
            }
            self.receive(on: connection)
        }
    }

    private func drain() {
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            handle(line: Data(line))
        }
    }

    private func write(_ object: [String: Any]) {
        guard let connection,
              let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        var payload = data
        payload.append(0x0A)
        connection.send(content: payload, completion: .idempotent)
    }

    private func handle(line: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let type = object["t"] as? String else { return }

        switch type {
        case "hello":
            let game = object["game"] as? String ?? "Free Fire"
            emit(.connected(game: game))
        case "state":
            emit(.state(object["on"] as? [String] ?? []))
        case "ack":
            if let id = object["id"] as? String {
                emit(.ack(id: id, on: object["on"] as? Bool ?? false))
            }
        default:
            break
        }
    }

    private func emit(_ event: BridgeEvent) {
        DispatchQueue.main.async { [weak self] in
            self?.onEvent?(event)
        }
    }
}
