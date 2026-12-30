//
//  CatalogView.swift
//  FF External
//
//  Pantalla "CATÁLOGO": tarjetas por categoría que se bajan de nuestro JSON
//  (enlace de descarga, tamaño y hash SHA-256) y quedan guardadas en la app
//  para aplicarlas sin volver a bajar. Solo muestra lo que corresponde al
//  modo de juego elegido: el juego y, en AIMBOT, la variante con o sin antena.
//

import SwiftUI

struct CatalogView: View {
    let mode: GameMode
    let onChangeMode: () -> Void
    let onClose: () -> Void

    @StateObject private var catalog = CatalogService()
    @StateObject private var manager = PatchManager()

    @State private var alertMessage: String?
    @State private var status: String?

    private static let aimOrder = ["CABEZA", "PECHO", "CUELLO", "DRAG"]

    private var filteredCategories: [(category: CatalogCategory, items: [CatalogItem])] {
        CatalogCategory.allCases.compactMap { category in
            let items = catalog.items(in: category, mode: mode)
            return items.isEmpty ? nil : (category, items)
        }
    }

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    modeBar
                    updateBar

                    if let status {
                        Text(status)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PanelTheme.online)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let message = catalog.refreshMessage {
                        Text(message)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(PanelTheme.accentLight)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let loadError = catalog.loadError {
                        Text(loadError)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PanelTheme.accentLight)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if filteredCategories.isEmpty {
                        emptyCard
                    } else {
                        ForEach(filteredCategories, id: \.category) { entry in
                            categorySection(entry.category, items: entry.items)
                        }
                    }

                    Text("Las tarjetas marcadas como EJEMPLO traen su archivo dentro de la app para probar la descarga; las reales se bajan del enlace que trae el catálogo.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await catalog.refresh()
        }
        .alert("No se pudo", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CATÁLOGO")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.textPrimary)
                Text("Baja los parches y guárdalos en la app para aplicarlos cuando quieras.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(PanelTheme.surface))
            }
            .buttonStyle(.plain)
        }
    }

    private var modeBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(PanelTheme.accent)
            Text(mode.gameName.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .kerning(0.8)
                .foregroundStyle(PanelTheme.textPrimary)
                .lineLimit(1)
            Text("·")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(PanelTheme.textSecondary)
            Image(systemName: mode.antenna ? "antenna.radiowaves.left.and.right" : "wifi.slash")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(PanelTheme.accentLight)
            Text(mode.antennaText)
                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .kerning(0.6)
                .foregroundStyle(PanelTheme.accentLight)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(action: onChangeMode) {
                Text("CAMBIAR")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .kerning(0.6)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(PanelTheme.accent.opacity(0.9)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(PanelTheme.accent.opacity(0.35), lineWidth: 1)
        )
    }

    private var updateBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(PanelTheme.textSecondary)
            Text(updateText)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button {
                Task { await catalog.refresh() }
            } label: {
                HStack(spacing: 6) {
                    if catalog.isRefreshing {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    Text("RECARGAR")
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .kerning(0.6)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(PanelTheme.surfaceRaised))
                .overlay(Capsule().stroke(PanelTheme.accent.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(catalog.isRefreshing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(PanelTheme.stroke, lineWidth: 1)
        )
    }

    private var updateText: String {
        if let date = catalog.lastUpdated {
            return "Actualizado \(Self.dateText(date))"
        }
        return "Catálogo de la app · sin actualizar"
    }

    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private var emptyCard: some View {        VStack(alignment: .leading, spacing: 8) {
            Text("No hay parches para \(mode.gameName) \(mode.antennaText.lowercased()).")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PanelTheme.textPrimary)
            Text("Prueba con el otro juego o con el otro modo de antena en CAMBIAR.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PanelTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    // MARK: - Categorías

    @ViewBuilder
    private func categorySection(_ category: CatalogCategory, items: [CatalogItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: category.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(PanelTheme.accent)
                Text(category.title)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.accentLight)
                Spacer()
                Text("\(items.count)")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.accent)
            }

            if category == .aimbot {
                ForEach(Self.aimOrder, id: \.self) { target in
                    let group = items.filter { ($0.target ?? "").uppercased() == target }
                    if !group.isEmpty {
                        Text(target)
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .kerning(1.2)
                            .foregroundStyle(PanelTheme.textSecondary)
                            .padding(.top, 2)
                        ForEach(group) { item in
                            itemCard(item)
                        }
                    }
                }
                let rest = items.filter { !Self.aimOrder.contains(($0.target ?? "").uppercased()) }
                ForEach(rest) { item in
                    itemCard(item)
                }
            } else {
                ForEach(items) { item in
                    itemCard(item)
                }
            }
        }
    }

    // MARK: - Tarjeta

    private func itemCard(_ item: CatalogItem) -> some View {
        let state = catalog.state(for: item)
        let applied = isApplied(item)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .fill(PanelTheme.accent.opacity(0.15))
                        .frame(width: 34, height: 34)
                    Image(systemName: item.category.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PanelTheme.accent)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PanelTheme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 5) {
                        if let target = item.target, !target.isEmpty {
                            tag(target, color: PanelTheme.accentLight)
                        }
                        if item.category == .aimbot {
                            tag(item.needsAntenna ? "CON ANTENA" : "SIN ANTENA",
                                color: PanelTheme.accentLight)
                        }
                        tag(item.gameName.uppercased(), color: PanelTheme.textSecondary)
                        if item.isSample {
                            tag("EJEMPLO", color: PanelTheme.accentLight)
                        }
                        if applied {
                            tag("APLICADO", color: PanelTheme.online)
                        }
                    }

                    Text("\(sizeText(item.size)) · sha256 \(shortHash(item.sha256))")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Text(item.relativePath)
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(PanelTheme.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            actionRow(item, state: state, applied: applied)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PanelTheme.stroke, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func actionRow(_ item: CatalogItem, state: DownloadState, applied: Bool) -> some View {
        switch state {
        case .notDownloaded:
            Button {
                Task { await catalog.download(item) }
            } label: {
                smallButtonLabel("DESCARGAR", symbol: "arrow.down.circle.fill", filled: true)
            }
            .buttonStyle(.plain)

        case .downloading:
            HStack(spacing: 8) {
                ProgressView().tint(PanelTheme.accent)
                Text("DESCARGANDO…")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .kerning(0.6)
                    .foregroundStyle(PanelTheme.textSecondary)
            }

        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text(message)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(PanelTheme.accentLight)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    Task { await catalog.download(item) }
                } label: {
                    smallButtonLabel("REINTENTAR", symbol: "arrow.clockwise", filled: true)
                }
                .buttonStyle(.plain)
            }

        case .downloaded:
            HStack(spacing: 8) {
                if applied {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(PanelTheme.online)
                        Text("EN LA APP · se quita desde PARCHES")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundStyle(PanelTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                } else {
                    Button {
                        apply(item)
                    } label: {
                        smallButtonLabel("APLICAR", symbol: "square.and.arrow.down.fill", filled: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(manager.busy)
                }
                Spacer(minLength: 4)
                Button {
                    catalog.deleteDownload(item)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(PanelTheme.surfaceRaised))
                        .overlay(Circle().stroke(PanelTheme.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(manager.busy)
            }
        }
    }

    private func smallButtonLabel(_ title: String, symbol: String, filled: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .kerning(0.7)
        }
        .foregroundStyle(filled ? Color.white : PanelTheme.accentLight)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Capsule().fill(filled ? PanelTheme.accent : PanelTheme.surfaceRaised)
        )
        .overlay(
            Capsule().stroke(filled ? Color.clear : PanelTheme.accent.opacity(0.45), lineWidth: 1)
        )
    }

    private func tag(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .heavy, design: .rounded))
            .kerning(0.4)
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().stroke(color.opacity(0.55), lineWidth: 1))
    }

    private func sizeText(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func shortHash(_ hash: String) -> String {
        guard hash.count > 8 else { return hash }
        return String(hash.prefix(8)) + "…"
    }

    // MARK: - Aplicar

    private func isApplied(_ item: CatalogItem) -> Bool {
        manager.patches(for: item.bundleID).contains { patch in
            patch.name == item.name && patch.files.contains { $0.relativePath == item.relativePath }
        }
    }

    private func apply(_ item: CatalogItem) {
        guard let container = GameContainer.cachedPath(for: item.bundleID) else {
            alertMessage = "No se pudo abrir la carpeta de \(item.gameName). Entra primero en CARPETA y busca el juego."
            return
        }
        guard let url = catalog.localURL(for: item), let data = try? Data(contentsOf: url) else {
            alertMessage = "No se encontró el archivo guardado. Bórralo y descárgalo otra vez."
            return
        }

        status = nil
        Task {
            do {
                if let password = item.packagePassword {
                    let package = try await Task.detached(priority: .userInitiated) {
                        try PatchPackageReader.decode(data, password: password)
                    }.value
                    let rules = package.rules.map { ReplacementFile(relativePath: $0.relativePath, data: $0.data) }
                    let bundle = package.rules.first?.bundleID ?? item.bundleID
                    try await manager.applyRules(name: item.name, bundleID: bundle, containerPath: container, rules: rules)
                } else {
                    try await manager.apply(name: item.name,
                                            bundleID: item.bundleID,
                                            containerPath: container,
                                            replacement: ReplacementFile(relativePath: item.relativePath, data: data))
                }
                status = "«\(item.name)» aplicado. Se quita desde PARCHES."
            } catch {
                let localized = error as? LocalizedError
                alertMessage = localized?.errorDescription ?? error.localizedDescription
            }
        }
    }
}

#Preview {
    CatalogView(mode: GameMode(bundleID: "com.dts.freefiremax", antenna: true),
                onChangeMode: {},
                onClose: {})
}
