//
//  AppGroups.swift
//  FF External
//
//  Busca un App Group utilizable. Primero el nuestro; si la app se firmó con
//  un certificado comprado (Muacert y similares) que trae su propio grupo en
//  el perfil, usa el que haya en los permisos de la firma o en el perfil
//  incrustado. El escape worse_query solo necesita un grupo con contenedor.
//

import Foundation
import Darwin

enum AppGroups {
    /// El que pedimos en nuestros entitlements.
    static let preferred = "group.com.ffexternal.app"

    private static let resolved: String? = {
        for group in candidates() {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil {
                return group
            }
        }
        return nil
    }()

    /// Grupo a usar en el escape. Si ninguno tiene contenedor devuelve el
    /// nuestro, para que el aviso de error hable de él.
    static var current: String { resolved ?? preferred }

    /// true si la firma trae algún App Group con contenedor de verdad.
    static var isAvailable: Bool { resolved != nil }

    private static func candidates() -> [String] {
        var list: [String] = [preferred]
        for group in entitlementGroups() where !list.contains(group) { list.append(group) }
        for group in profileGroups() where !list.contains(group) { list.append(group) }
        return list.filter { !$0.isEmpty && !$0.contains("*") }
    }

    /// Application groups con los que se firmó la app. Se leen con las
    /// funciones privadas de Security igual que hace el external de
    /// referencia (SecTaskCreateFromSelf + SecTaskCopyValueForEntitlement).
    private static func entitlementGroups() -> [String] {
        guard let security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW) else {
            return []
        }
        defer { dlclose(security) }

        typealias CreateFn = @convention(c) (CFAllocator?) -> OpaquePointer?
        typealias CopyFn = @convention(c) (OpaquePointer?, CFString?, UnsafeMutableRawPointer?) -> CFTypeRef?

        guard let createPtr = dlsym(security, "SecTaskCreateFromSelf"),
              let copyPtr = dlsym(security, "SecTaskCopyValueForEntitlement") else {
            return []
        }
        let create = unsafeBitCast(createPtr, to: CreateFn.self)
        let copy = unsafeBitCast(copyPtr, to: CopyFn.self)

        guard let task = create(kCFAllocatorDefault) else { return [] }
        defer { if let unmanaged = _SecTaskRelease { unmanaged(task) } }
        guard let value = copy(task, "com.apple.security.application-groups" as CFString, nil) else {
            return []
        }
        return value as? [String] ?? []
    }

    private typealias ReleaseFn = @convention(c) (OpaquePointer?) -> Void

    /// SecTaskCreateFromSelf devuelve un objeto que se suelta con CFRelease.
    private static let _SecTaskRelease: ReleaseFn? = {
        guard let security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
              let ptr = dlsym(security, "CFRelease") else { return nil }
        return unsafeBitCast(ptr, to: ReleaseFn.self)
    }()

    /// Application groups del perfil incrustado (embedded.mobileprovision).
    private static func profileGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)) else {
            return []
        }
        guard let end = data.range(of: Data("</plist>".utf8), options: [], in: start.lowerBound..<data.count) else {
            return []
        }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }
        return groups
    }
}
