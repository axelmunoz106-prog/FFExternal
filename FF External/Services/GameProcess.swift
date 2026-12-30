//
//  GameProcess.swift
//  FF External
//
//  Saber si Free Fire o Free Fire MAX están abiertos ahora mismo, para no
//  tocar sus archivos mientras corren.
//

import Foundation
import Darwin

enum GameProcess {
    struct Process {
        let pid: pid_t
        let name: String
    }

    /// Procesos abiertos ahora mismo (nombre corto del ejecutable y PID).
    static func runningProcesses() -> [Process] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }

        let count = size / MemoryLayout<kinfo_proc>.stride
        var list = [kinfo_proc](repeating: kinfo_proc(), count: count)
        guard sysctl(&mib, 4, &list, &size, nil, 0) == 0 else { return [] }

        let current = getpid()
        var result: [Process] = []
        for item in list {
            let pid = item.kp_proc.p_pid
            guard pid > 0, pid != current else { continue }

            var comm = item.kp_proc.p_comm
            let name = withUnsafePointer(to: &comm) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: 17) { String(cString: $0) }
            }
            result.append(Process(pid: pid, name: name))
        }
        return result
    }

    /// Comprueba si ESE juego está abierto: com.dts.freefireth (Free Fire) o
    /// com.dts.freefiremax (Free Fire MAX).
    static func isRunning(bundleID: String) -> Bool {
        let wantsMax = bundleID.lowercased().contains("max")
        return runningProcesses().contains { process in
            let lower = process.name.lowercased()
            guard lower.contains("free fire") || lower.contains("freefire") else { return false }
            return lower.contains("max") == wantsMax
        }
    }

    /// Nombre para mostrar según el bundle id del juego.
    static func displayName(for bundleID: String) -> String {
        bundleID.lowercased().contains("max") ? "Free Fire MAX" : "Free Fire"
    }
}
