//
//  GameAccessView.swift
//  FF External
//
//  Pantalla "CARPETA DEL JUEGO": busca Free Fire / Free Fire MAX, pide al
//  sistema permiso sobre su carpeta con el escape y muestra el resultado.
//

import SwiftUI

struct GameAccessView: View {
    @StateObject private var container = GameContainer()
    @Environment(\.dismiss) private var dismiss
    @State private var showGuide = false

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    ForEach(GameContainer.games) { game in
                        gameCard(game)
                    }

                    Text("El panel no modifica el juego: usa el escape worse_query (iOS 26 y 27) para que el sistema le dé permiso sobre la carpeta de datos. Usa el App Group que traiga la firma (el nuestro es \(GameContainer.appGroup)); si el perfil no trae ninguno, lo avisa al buscar.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)

                    Button {
                        showGuide = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "questionmark.circle.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text("GUÍA DE FIRMA CON APP GROUP")
                                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                                .kerning(0.6)
                        }
                        .foregroundStyle(PanelTheme.accentLight)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(PanelTheme.surfaceRaised)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(PanelTheme.accent.opacity(0.4), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showGuide) {
            SigningGuideView()
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("CARPETA DEL JUEGO")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.textPrimary)
                Text("Busca el juego instalado y abre su carpeta de datos.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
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

    private func gameCard(_ game: GameContainer.Game) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(PanelTheme.accent.opacity(0.16))
                        .frame(width: 38, height: 38)
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PanelTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(game.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PanelTheme.textPrimary)
                    Text(game.id)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                }
                Spacer(minLength: 4)
                badge(for: container.state(for: game))
            }

            switch container.state(for: game) {
            case .unknown:
                EmptyView()

            case .searching:
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(PanelTheme.accent)
                    Text("Buscando la carpeta… puede tardar unos segundos.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                }

            case .found(let path):
                VStack(alignment: .leading, spacing: 6) {
                    Text(path)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Image(systemName: container.hasGameData(game) ? "checkmark.circle.fill" : "questionmark.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(container.hasGameData(game) ? PanelTheme.online : PanelTheme.accentLight)
                        Text(container.hasGameData(game)
                             ? "Datos del juego encontrados (\(GameContainer.gameDataFolder))"
                             : "Carpeta abierta, pero todavía no hay \(GameContainer.gameDataFolder). Abre el juego una vez.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(PanelTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

            case .failed(let message):
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelTheme.accentLight)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if container.state(for: game) != .searching {
                Button {
                    Task { await container.locate(game) }
                } label: {
                    Text(actionTitle(for: container.state(for: game)))
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .kerning(0.6)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(PanelTheme.accent.opacity(0.92))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PanelTheme.stroke, lineWidth: 1)
        )
    }

    private func actionTitle(for state: GameContainer.State) -> String {
        switch state {
        case .found:
            return "COMPROBAR DE NUEVO"
        case .failed:
            return "REINTENTAR"
        default:
            return "BUSCAR CARPETA"
        }
    }

    @ViewBuilder
    private func badge(for state: GameContainer.State) -> some View {
        switch state {
        case .unknown:
            tag("SIN BUSCAR", color: PanelTheme.textSecondary)
        case .searching:
            tag("BUSCANDO", color: PanelTheme.accentLight)
        case .found:
            tag("ACCESO OK", color: PanelTheme.online)
        case .failed:
            tag("SIN ACCESO", color: PanelTheme.accentLight)
        }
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
}

#Preview {
    GameAccessView()
}
