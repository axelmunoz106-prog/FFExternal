//
//  Verify.swift
//  Comprobaciones de la lógica de FF External que se pueden correr en la Mac:
//  catálogos, filtros, hashes y el ciclo de vida de los parches (aplicar,
//  respaldo, choque, quitar y restaurar) sobre una carpeta de juego simulada.
//
//  Uso:
//    swiftc -parse-as-library -o tools/verify/verify-bin \
//      "FF External/Services/CatalogService.swift" \
//      "FF External/Services/GameMode.swift" \
//      "FF External/Services/PatchManager.swift" \
//      "FF External/Services/WorseQuery.swift" \
//      "FF External/Services/GameContainer.swift" \
//      "FF External/Services/GameProcess.swift" \
//      "FF External/Services/AppGroups.swift" \
//      "FF External/Services/PatchPackage.swift" \
//      tools/verify/Verify.swift
//    tools/verify/verify-bin
//

import Foundation
import CryptoKit

@main
enum Verify {
    static var failures = 0
    static var checks = 0

    static func check(_ condition: Bool, _ name: String) {
        checks += 1
        if condition {
            print("OK   \(name)")
        } else {
            failures += 1
            print("FAIL \(name)")
        }
    }

    static func expectError(_ name: String, _ block: () throws -> Void, matching: (PatchError) -> Bool) {
        do {
            try block()
            check(false, name + " (no lanzó error)")
        } catch let error as PatchError {
            check(matching(error), name)
        } catch {
            check(false, name + " (otro error: \(error))")
        }
    }

    static func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func main() async {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: fm.currentDirectoryPath)

        // 1. Catálogos
        let bundledURL = root.appendingPathComponent("FF External/Resources/Catalog.json")
        let publishedURL = root.appendingPathComponent("catalog/Catalog.json")
        var bundled: CatalogDocument?
        var published: CatalogDocument?
        do {
            bundled = try JSONDecoder().decode(CatalogDocument.self, from: Data(contentsOf: bundledURL))
            check(bundled?.items.count == 13, "catálogo incluido decodifica con 13 tarjetas")
        } catch {
            check(false, "catálogo incluido decodifica (\(error))")
        }
        do {
            published = try JSONDecoder().decode(CatalogDocument.self, from: Data(contentsOf: publishedURL))
            check(published?.items.count == 13, "catálogo publicado decodifica con 13 tarjetas")
        } catch {
            check(false, "catálogo publicado decodifica (\(error))")
        }

        for (name, doc) in [("incluido", bundled), ("publicado", published)] {
            guard let items = doc?.items else { continue }
            check(Set(items.map { $0.id }).count == items.count, "ids únicos en catálogo \(name)")
            let aim = items.filter { $0.category == .aimbot }
            check(aim.allSatisfy { $0.antenna != nil }, "todo AIMBOT de \(name) trae antenna")
            check(items.allSatisfy { $0.sha256.count == 64 && $0.size > 0 }, "tamaño y sha256 completos en \(name)")
        }

        // 2. Filtro por modo
        if let items = bundled?.items {
            let th = "com.dts.freefireth"
            let max = "com.dts.freefiremax"
            func count(_ mode: GameMode, _ category: CatalogCategory) -> Int {
                CatalogItem.filter(items, category: category, mode: mode).count
            }
            check(count(GameMode(bundleID: th, antenna: true), .aimbot) == 4 &&
                  count(GameMode(bundleID: th, antenna: true), .outfits) == 1,
                  "modo Free Fire con antena (4 AIM V1)")
            check(count(GameMode(bundleID: th, antenna: false), .aimbot) == 0 &&
                  count(GameMode(bundleID: th, antenna: false), .outfits) == 1,
                  "modo Free Fire sin antena")
            check(count(GameMode(bundleID: max, antenna: true), .aimbot) == 5 &&
                  count(GameMode(bundleID: max, antenna: true), .outfits) == 1 &&
                  count(GameMode(bundleID: max, antenna: true), .weapons) == 2,
                  "modo Free Fire MAX con antena (AIMBOT + 4 AIM V2)")
            check(count(GameMode(bundleID: max, antenna: false), .aimbot) == 0 &&
                  count(GameMode(bundleID: max, antenna: false), .outfits) == 1 &&
                  count(GameMode(bundleID: max, antenna: false), .weapons) == 2,
                  "modo Free Fire MAX sin antena")
            let aimNames = Set(CatalogItem.filter(items, category: .aimbot, mode: GameMode(bundleID: max, antenna: true)).map { $0.name })
            check(aimNames == ["AIMBOT", "HS CUELLO V2", "HS DRAGG V2", "HS HEADD V2", "HS PECHO V2"],
                  "AIMBOT con antena muestra AIMBOT y los 4 paquetes V2")
        }

        // 3. Hashes de los archivos publicados e igualdad con el catálogo incluido
        if let publishedItems = published?.items {
            var ok = true
            for item in publishedItems {
                guard let urlString = item.url,
                      let name = URL(string: urlString)?.lastPathComponent else { ok = false; continue }
                let filesURL = root.appendingPathComponent("catalog/files/\(name)")
                let packagesURL = root.appendingPathComponent("catalog/packages/\(name)")
                let url = FileManager.default.fileExists(atPath: filesURL.path) ? filesURL : packagesURL
                guard let data = try? Data(contentsOf: url) else { ok = false; continue }
                if data.count != item.size || sha(data) != item.sha256 { ok = false }
            }
            check(ok, "archivos y paquetes publicados coinciden con tamaño y sha256")
            let bundledItems = bundled?.items ?? []
            let sameIDs = bundledItems.map { $0.id } == publishedItems.map { $0.id }
            let sameHashes = bundledItems.map { $0.sha256 } == publishedItems.map { $0.sha256 }
            check(sameIDs && sameHashes, "el catálogo incluido coincide con el publicado")
        }

        // 3b. Paquetes .3105 del external: se abren con la contraseña del catálogo
        let packageURL = root.appendingPathComponent("catalog/packages/hs-headd-v2.3105")
        if let raw = try? Data(contentsOf: packageURL) {
            do {
                let package = try PatchPackageReader.decode(raw, password: "moonxcheat")
                let rule = package.rules.first
                check(package.name == "HS HEADD V2" && package.rules.count == 1 &&
                      rule?.bundleID == "com.dts.freefiremax" &&
                      rule?.relativePath.hasSuffix("assetintegrator-x") == false &&
                      rule?.relativePath == "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.JV5ox4JAgWmTes~2BQunuAmJqR5S8~3D" &&
                      rule?.data.count == 46720,
                      "el paquete .3105 HS HEADD V2 se descifra y trae su regla")
                var rejected = false
                do { _ = try PatchPackageReader.decode(raw, password: "otra") } catch { rejected = true }
                check(rejected, "contraseña incorrecta rechazada")
            } catch {
                check(false, "el paquete .3105 se descifra (\(error))")
            }
        } else {
            check(false, "falta catalog/packages/hs-headd-v2.3105")
        }

        // 4. Ciclo de vida de un parche sobre una carpeta de juego simulada
        let tmp = fm.temporaryDirectory.appendingPathComponent("ff-verify-\(UUID().uuidString)")
        let container = tmp.appendingPathComponent("GameContainer")
        let relativePath = "Documents/contentcache/Optional/ios/gameassetbundles/shaders.ABC~3D"
        let targetURL = container.appendingPathComponent(relativePath)
        let library = PatchLibrary(root: tmp.appendingPathComponent("Library"))
        do {
            try fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("ORIGINAL".utf8).write(to: targetURL)
        } catch {
            check(false, "preparar carpeta simulada (\(error))")
            exit(2)
        }

        var manifest = PatchLibrary.Manifest()
        let bundle = "com.dts.freefiremax"

        do {
            let patch = try library.apply(name: "Prueba",
                                          bundleID: bundle,
                                          containerPath: container.path,
                                          replacement: ReplacementFile(relativePath: relativePath, data: Data("NUEVO".utf8)),
                                          manifest: &manifest)
            check(fm.fileExists(atPath: targetURL.path) &&
                  (try? Data(contentsOf: targetURL)) == Data("NUEVO".utf8), "aplicar escribe el reemplazo")
            check(manifest.patches.count == 1 && patch.files.count == 1, "manifiesto anota el parche")
            let backup = library.backupsURL.appendingPathComponent(patch.files[0].backupName)
            check((try? Data(contentsOf: backup)) == Data("ORIGINAL".utf8), "respaldo guarda el original")
            check(patch.files[0].originalSize == 8, "tamaño del original anotado")
            check(library.load().patches.count == 1, "manifiesto persistido en disco")

            expectError("otro parche no pisa el archivo", {
                _ = try library.apply(name: "Otro",
                                      bundleID: bundle,
                                      containerPath: container.path,
                                      replacement: ReplacementFile(relativePath: relativePath, data: Data("OTRO".utf8)),
                                      manifest: &manifest)
            }, matching: { error in
                if case .anotherPatchOwns(_, _) = error { return true }
                return false
            })
            check((try? Data(contentsOf: targetURL)) == Data("NUEVO".utf8) && manifest.patches.count == 1,
                  "el choque no toca el archivo ni el manifiesto")

            expectError("ruta con .. rechazada", {
                _ = try library.apply(name: "Mal", bundleID: bundle, containerPath: container.path,
                                      replacement: ReplacementFile(relativePath: "Documents/../x", data: Data([1])),
                                      manifest: &manifest)
            }, matching: { error in
                if case .invalidPath = error { return true }
                return false
            })

            expectError("reemplazo vacío rechazado", {
                _ = try library.apply(name: "Vacio", bundleID: bundle, containerPath: container.path,
                                      replacement: ReplacementFile(relativePath: "Documents/otro.bin", data: Data()),
                                      manifest: &manifest)
            }, matching: { error in
                if case .emptyReplacement = error { return true }
                return false
            })

            expectError("archivo que no existe en el juego", {
                _ = try library.apply(name: "Falta", bundleID: bundle, containerPath: container.path,
                                      replacement: ReplacementFile(relativePath: "Documents/no-esta.bin", data: Data([1])),
                                      manifest: &manifest)
            }, matching: { error in
                if case .targetMissing(_) = error { return true }
                return false
            })

            check(PatchLibrary.findTargets(named: "shaders.ABC~3D", containerPath: container.path) == [relativePath],
                  "findTargets encuentra el archivo por nombre")
            check(PatchLibrary.findTargets(named: "otro.bin", containerPath: container.path).isEmpty,
                  "findTargets no inventa resultados")

            try library.remove(patchID: patch.id, containerPath: container.path, manifest: &manifest)
            check((try? Data(contentsOf: targetURL)) == Data("ORIGINAL".utf8), "quitar devuelve el original")
            check(manifest.patches.isEmpty && !fm.fileExists(atPath: backup.path),
                  "quitar limpia manifiesto y respaldo")

            _ = try library.apply(name: "Prueba 2", bundleID: bundle, containerPath: container.path,
                                  replacement: ReplacementFile(relativePath: relativePath, data: Data("DOS".utf8)),
                                  manifest: &manifest)
            let restored = try library.restoreAll(bundleID: bundle, containerPath: container.path, manifest: &manifest)
            check(restored == 1 && (try? Data(contentsOf: targetURL)) == Data("ORIGINAL".utf8),
                  "restaurar todo devuelve el original")
            check(manifest.patches.isEmpty, "restaurar todo limpia el manifiesto")
            check(library.load().patches.isEmpty, "restaurar todo queda guardado en disco")
        } catch {
            check(false, "ciclo de vida del parche sin errores inesperados (\(error))")
        }
        try? fm.removeItem(at: tmp)

        // 5. Escape: caminos y códigos
        let missingPath = WorseQuery.consume(path: "/no/existe-\(UUID().uuidString)", group: "group.com.ffexternal.app")
        check(missingPath == -255, "escape devuelve -255 si la carpeta no existe")
        let noGroup = WorseQuery.consume(path: root.path, group: "group.com.ffexternal.app")
        check(noGroup == -1 || noGroup >= 0, "escape sin App Group devuelve -1 (o handle si lo hubiera)")
        check(WorseQuery.errorName(for: -1).contains("App Group"), "nombre de error del App Group")
        check(!GameProcess.isRunning(bundleID: "com.dts.freefireth"), "detección de proceso: Free Fire no corre en la Mac")

        print("\n\(checks) comprobaciones, \(failures) fallos")
        exit(failures == 0 ? 0 : 1)
    }
}
