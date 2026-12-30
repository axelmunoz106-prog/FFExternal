//
//  PatchesView.swift
//  FF External
//
//  Pantalla "PARCHES": aplica un reemplazo en la carpeta del juego con copia
//  de seguridad del original, y deja quitar un parche o restaurar todo.
//

import SwiftUI
import UniformTypeIdentifiers

struct PatchesView: View {
    @StateObject private var manager = PatchManager()
    @Environment(\.dismiss) private var dismiss

    @State private var containers: [String: String] = [:]
    @State private var bundleID = ""
    @State private var showFilePicker = false
    @State private var replacementName = ""
    @State private var replacementData: Data?
    @State private var relativePath = ""
    @State private var matches: [String] = []
    @State private var searchingMatches = false
    @State private var dialog: PatchDialog?
    @State private var status: String?

    private enum PatchDialog: Identifiable {
        case error(String)
        case confirmRemove(InstalledPatch)
        case confirmRestore(String)

        var id: String {
            switch self {
            case .error(let message): return "error-\(message)"
            case .confirmRemove(let patch): return "remove-\(patch.id.uuidString)"
            case .confirmRestore(let bundleID): return "restore-\(bundleID)"
            }
        }
    }

    private var gameName: String {
        GameContainer.games.first { $0.id == bundleID }?.name ?? "Free Fire"
    }

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    if containers.isEmpty {
                        noContainerCard
                    } else {
                        gameSelector
                        applyCard
                        appliedSection
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: loadContainers)
        .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { picked(url) }
            case .failure:
                break
            }
        }
        .alert(item: $dialog) { item -> Alert in
            switch item {
            case .error(let message):
                return Alert(title: Text("No se pudo"), message: Text(message), dismissButton: .default(Text("OK")))
            case .confirmRemove(let patch):
                return Alert(title: Text("¿Quitar parche?"),
                             message: Text("Se devuelve el archivo original de \(patch.name). Cierra el juego antes de quitarlo."),
                             primaryButton: .destructive(Text("Quitar")) { removePatch(patch) },
                             secondaryButton: .cancel(Text("Cancelar")))
            case .confirmRestore(let bundleID):
                return Alert(title: Text("¿Restaurar todo?"),
                             message: Text("Se quitan todos los parches activos y vuelven los archivos originales del juego."),
                             primaryButton: .destructive(Text("Restaurar")) { restoreAll(bundleID) },
                             secondaryButton: .cancel(Text("Cancelar")))
            }
        }
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("PARCHES")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.textPrimary)
                Text("Aplica un reemplazo con respaldo del original y deja quitarlo o restaurar todo.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(PanelTheme.surface))
            }
            .buttonStyle(.plain)
        }
    }

    private var noContainerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Todavía no hay carpeta del juego.")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PanelTheme.textPrimary)
            Text("Entra en CARPETA DEL JUEGO y busca el juego. Después vuelve aquí para aplicar parches.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PanelTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    // MARK: - Juego

    private var gameSelector: some View {
        HStack(spacing: 10) {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(PanelTheme.accent)
            if containers.count > 1 {
                Menu {
                    ForEach(GameContainer.games.filter { containers[$0.id] != nil }) { game in
                        Button(game.name) {
                            bundleID = game.id
                            status = nil
                            replacementName = ""
                            replacementData = nil
                            relativePath = ""
                            matches = []
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(gameName)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PanelTheme.textPrimary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(PanelTheme.textSecondary)
                    }
                }
            } else {
                Text(gameName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PanelTheme.textPrimary)
            }
            Spacer()
            tag("CARPETA LISTA", color: PanelTheme.online)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PanelTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    // MARK: - Aplicar

    private var applyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("APLICAR REEMPLAZO")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .kerning(1)
                .foregroundStyle(PanelTheme.accentLight)

            Button {
                showFilePicker = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: replacementName.isEmpty ? "doc.badge.plus" : "doc.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PanelTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(replacementName.isEmpty ? "ELEGIR ARCHIVO DE REEMPLAZO" : replacementName)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PanelTheme.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if let data = replacementData {
                            Text(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(PanelTheme.textSecondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(PanelTheme.textSecondary)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PanelTheme.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)

            if !replacementName.isEmpty {
                if searchingMatches {
                    HStack(spacing: 8) {
                        ProgressView().tint(PanelTheme.accent)
                        Text("Buscando ese archivo dentro del juego…")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PanelTheme.textSecondary)
                    }
                } else if matches.isEmpty {
                    TextField("Documents/contentcache/...", text: $relativePath)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(PanelTheme.textPrimary)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(PanelTheme.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
                    Text("No hay un archivo con ese nombre dentro del juego: escribe la ruta relativa a su carpeta.")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Archivo del juego que se reemplaza:")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PanelTheme.textSecondary)
                    VStack(spacing: 8) {
                        ForEach(matches, id: \.self) { path in
                            matchRow(path)
                        }
                    }
                }

                Button {
                    applyPatch()
                } label: {
                    HStack(spacing: 8) {
                        if manager.busy {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "square.and.arrow.down.fill")
                        }
                        Text("APLICAR PARCHE")
                            .kerning(0.8)
                    }
                    .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(PanelTheme.accent))
                    .opacity(canApply ? 1 : 0.45)
                }
                .buttonStyle(.plain)
                .disabled(!canApply)
            }

            if let status {
                Text(status)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PanelTheme.online)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PanelTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    private var canApply: Bool {
        replacementData != nil && !relativePath.isEmpty && !manager.busy
    }

    private func matchRow(_ path: String) -> some View {
        let selected = relativePath == path
        return Button {
            relativePath = path
            status = nil
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? PanelTheme.accent : PanelTheme.textSecondary)
                Text(path)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(PanelTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? PanelTheme.accent.opacity(0.14) : PanelTheme.surfaceRaised))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(selected ? PanelTheme.accent.opacity(0.55) : PanelTheme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Aplicados

    private var appliedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("APLICADOS")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.accentLight)
                Spacer()
                Text("\(manager.patches(for: bundleID).count)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.accent)
            }

            let patches = manager.patches(for: bundleID)
            if patches.isEmpty {
                Text("No hay parches aplicados en \(gameName).")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
            } else {
                ForEach(patches) { patch in
                    patchRow(patch)
                }

                Button {
                    dialog = .confirmRestore(bundleID)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.counterclockwise.circle.fill")
                        Text("RESTAURAR TODO")
                            .kerning(0.8)
                    }
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.accentLight)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(PanelTheme.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(PanelTheme.accent.opacity(0.4), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(manager.busy)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PanelTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    private func patchRow(_ patch: InstalledPatch) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(patch.name)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(PanelTheme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    ForEach(patch.files, id: \.relativePath) { file in
                        Text(file.relativePath)
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(PanelTheme.textSecondary)
                            .lineLimit(2)
                    }
                    Text(Self.dateText(patch.appliedAt))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary.opacity(0.7))
                }
                Spacer(minLength: 4)
                Button {
                    dialog = .confirmRemove(patch)
                } label: {
                    Text("QUITAR")
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .kerning(0.6)
                        .foregroundStyle(PanelTheme.accentLight)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().stroke(PanelTheme.accent.opacity(0.5), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(manager.busy)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PanelTheme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    private func tag(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
            .kerning(0.5)
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().stroke(color.opacity(0.55), lineWidth: 1))
    }

    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    // MARK: - Acciones

    private func loadContainers() {
        var found: [String: String] = [:]
        for game in GameContainer.games {
            if let path = GameContainer.cachedPath(for: game.id) {
                found[game.id] = path
            }
        }
        containers = found
        if bundleID.isEmpty || found[bundleID] == nil {
            bundleID = GameContainer.games.first { found[$0.id] != nil }?.id ?? ""
        }
    }

    private func picked(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            dialog = .error("No se pudo leer el archivo elegido.")
            return
        }
        replacementName = url.lastPathComponent
        replacementData = data
        relativePath = ""
        matches = []
        status = nil

        guard let container = containers[bundleID] else { return }
        let fileName = url.lastPathComponent
        searchingMatches = true
        Task.detached(priority: .userInitiated) {
            let found = PatchLibrary.findTargets(named: fileName, containerPath: container)
            await MainActor.run {
                matches = found
                if found.count == 1 { relativePath = found[0] }
                searchingMatches = false
            }
        }
    }

    private func applyPatch() {
        guard let container = containers[bundleID], let data = replacementData else { return }
        let name = replacementName
        let path = relativePath
        status = nil
        Task {
            do {
                try await manager.apply(name: name,
                                        bundleID: bundleID,
                                        containerPath: container,
                                        replacement: ReplacementFile(relativePath: path, data: data))
                status = "Parche aplicado: el original quedó guardado."
                replacementName = ""
                replacementData = nil
                relativePath = ""
                matches = []
            } catch {
                dialog = .error(message(for: error))
            }
        }
    }

    private func removePatch(_ patch: InstalledPatch) {
        guard let container = containers[patch.bundleID] else { return }
        Task {
            do {
                try await manager.remove(patch, containerPath: container)
                status = "Original restaurado."
            } catch {
                dialog = .error(message(for: error))
            }
        }
    }

    private func restoreAll(_ bundleID: String) {
        guard let container = containers[bundleID] else { return }
        Task {
            do {
                let count = try await manager.restoreAll(bundleID: bundleID, containerPath: container)
                status = count == 1 ? "Original restaurado." : "Listo: \(count) archivos originales restaurados."
            } catch {
                dialog = .error(message(for: error))
            }
        }
    }

    private func message(for error: Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}

#Preview {
    PatchesView()
}
