//
//  ProcessMemory.swift
//  FF External
//
//  El external trabaja con el Free Fire normal, sin tocarlo ni meterle nada:
//  busca el proceso abierto, pide su task port y lee o escribe memoria desde
//  la app.
//

import Foundation
import Darwin

// Las funciones mach_vm_* viven en libSystem pero no vienen en el módulo de
// Swift; se declaran a mano con su firma C.
@_silgen_name("mach_vm_read_overwrite")
private func _mach_vm_read_overwrite(_ targetTask: UInt32,
                                     _ address: UInt64,
                                     _ size: UInt64,
                                     _ data: UInt64,
                                     _ outsize: UnsafeMutablePointer<UInt64>) -> Int32

@_silgen_name("mach_vm_write")
private func _mach_vm_write(_ targetTask: UInt32,
                            _ address: UInt64,
                            _ data: UInt,
                            _ dataCount: UInt32) -> Int32

@_silgen_name("mach_vm_region")
private func _mach_vm_region(_ targetTask: UInt32,
                             _ address: UnsafeMutablePointer<UInt64>,
                             _ size: UnsafeMutablePointer<UInt64>,
                             _ flavor: Int32,
                             _ info: UnsafeMutablePointer<Int32>!,
                             _ infoCount: UnsafeMutablePointer<UInt32>,
                             _ objectName: UnsafeMutablePointer<UInt32>) -> Int32

final class ProcessMemory {
    struct Process {
        let pid: pid_t
        let name: String
    }

    private let mhMagic64: UInt32 = 0xfeedfacf
    private let mhExecute: UInt32 = 2
    /// VM_REGION_BASIC_INFO_64 (mach/vm_region.h)
    private let regionBasicInfo64: Int32 = 9
    private let ok: Int32 = 0 // KERN_SUCCESS

    private(set) var pid: pid_t = 0
    private(set) var task: mach_port_t = 0
    private(set) var imageBase: UInt64 = 0

    var isAttached: Bool { task != 0 }

    // MARK: - Buscar y abrir el proceso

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

    /// Busca entre los procesos abiertos el de Free Fire (o Free Fire MAX).
    static func findGame() -> Process? {
        runningProcesses().first { process in
            let lower = process.name.lowercased()
            return lower.contains("free fire") || lower.contains("freefire")
        }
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

    /// Pide el task port del juego. En un iPhone con Free Fire normal esto
    /// solo lo concede el sistema con jailbreak o TrollStore.
    func attach(to process: Process) -> Bool {
        var port: mach_port_t = 0
        guard task_for_pid(mach_task_self_, process.pid, &port) == KERN_SUCCESS else { return false }

        task = port
        pid = process.pid
        imageBase = locateMainImage()
        if imageBase == 0 {
            detach()
            return false
        }
        return true
    }

    func detach() {
        if task != 0 {
            mach_port_deallocate(mach_task_self_, task)
        }
        task = 0
        pid = 0
        imageBase = 0
    }

    /// El juego sigue vivo mientras su PID exista y su cabecera se pueda leer.
    var isAlive: Bool {
        guard task != 0, pid > 0, imageBase != 0 else { return false }
        guard kill(pid, 0) == 0 else { return false }
        var magic: UInt32 = 0
        return read(address: imageBase, into: &magic, size: 4) && magic == mhMagic64
    }

    // MARK: - Memoria

    func read<T>(address: UInt64, into value: inout T, size: Int) -> Bool {
        guard task != 0, size > 0, size <= MemoryLayout<T>.size else { return false }
        var outSize: UInt64 = 0
        let result = withUnsafeMutablePointer(to: &value) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: size) { bytes in
                _mach_vm_read_overwrite(task,
                                        address,
                                        UInt64(size),
                                        UInt64(UInt(bitPattern: bytes)),
                                        &outSize)
            }
        }
        return result == ok && Int(outSize) == size
    }

    func write(address: UInt64, bytes: Data) -> Bool {
        guard task != 0, !bytes.isEmpty else { return false }
        var buffer = [UInt8](bytes)
        let result = buffer.withUnsafeMutableBytes { raw -> Int32 in
            let pointer = UInt(UInt(bitPattern: raw.baseAddress))
            return _mach_vm_write(task, address, pointer, UInt32(bytes.count))
        }
        return result == ok
    }

    // MARK: - Base del ejecutable

    /// Recorre las regiones de memoria del juego hasta dar con la cabecera
    /// Mach-O del ejecutable principal.
    private func locateMainImage() -> UInt64 {
        var address: UInt64 = 0
        while true {
            var size: UInt64 = 0
            var info = [Int32](repeating: 0, count: 16)
            var count: UInt32 = UInt32(info.count)
            var objectName: UInt32 = 0

            let result = info.withUnsafeMutableBufferPointer { buffer in
                _mach_vm_region(task, &address, &size, regionBasicInfo64, buffer.baseAddress, &count, &objectName)
            }
            guard result == ok, size > 0 else { return 0 }

            var header = [UInt32](repeating: 0, count: 8)
            if read(address: address, into: &header, size: 32),
               header[0] == mhMagic64,
               header[3] == mhExecute {
                return address
            }
            address += size
        }
    }
}
