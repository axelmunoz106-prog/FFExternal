//
//  PanelHomeView.swift
//  FF External
//
//  Pantalla principal: estado real del juego y accesos al catálogo, a los
//  parches y a la carpeta del juego.
//

import SwiftUI

struct PanelHomeView: View {
    @EnvironmentObject private var store: PanelStore
    @State private var showGameAccess = false
    @State private var showPatches = false
    @State private var showCatalog = false
    @State private var showGuide = false
    @State private var showInjector = false

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    statusCard

                    Button {
                        showInjector = true
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.18))
                                    .frame(width: 38, height: 38)
                                Image(systemName: "scope")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("AIMBODY")
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .kerning(1)
                                    .foregroundStyle(.white)
                                Text("Enciende y apaga los mods de un toque")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.75))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.8))
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(PanelTheme.accent)
                        )
                        .shadow(color: PanelTheme.accent.opacity(0.45), radius: 16, y: 4)
                    }
                    .buttonStyle(.plain)

                    Button {
                        showCatalog = true
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(PanelTheme.accent.opacity(0.18))
                                    .frame(width: 38, height: 38)
                                Image(systemName: "square.grid.2x2.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(PanelTheme.accentLight)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CATÁLOGO")
                                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                                    .kerning(1)
                                    .foregroundStyle(PanelTheme.textPrimary)
                                Text("Elige tu juego y baja parches")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(PanelTheme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(PanelTheme.textSecondary)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(PanelTheme.surfaceRaised)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(PanelTheme.accent.opacity(0.4), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 10) {
                        shortcutButton("PARCHES", symbol: "doc.on.doc.fill") {
                            showPatches = true
                        }
                        shortcutButton("CARPETA", symbol: "folder.fill") {
                            showGameAccess = true
                        }
                    }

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

                    Text("External para Free Fire · gratis y sin licencia. No toca el juego: le abre su carpeta de datos y reemplaza los archivos de cada función, con respaldo.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .background(PanelTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showGameAccess) {
            GameAccessView()
        }
        .sheet(isPresented: $showPatches) {
            PatchesView()
        }
        .sheet(isPresented: $showCatalog) {
            CatalogGateView()
        }
        .sheet(isPresented: $showInjector) {
            InjectorView(onClose: { showInjector = false })
        }
        .sheet(isPresented: $showGuide) {
            SigningGuideView()
        }
    }

    // MARK: - Cabecera

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("FF EXTERNAL")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.textPrimary)
                Spacer()
                Text("GRATIS")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .kerning(0.8)
                    .foregroundStyle(PanelTheme.online)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().stroke(PanelTheme.online.opacity(0.55), lineWidth: 1))
            }
            Text("Funciones para Free Fire · con el juego normal instalado")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    // MARK: - Estado

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("ESTADO")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .kerning(1)
                .foregroundStyle(PanelTheme.accentLight)

            statusRow("Free Fire", value: store.freeFireRunning ? "ABIERTO" : "CERRADO", on: store.freeFireRunning)
            statusRow("Free Fire MAX", value: store.freeFireMaxRunning ? "ABIERTO" : "CERRADO", on: store.freeFireMaxRunning)
            statusRow("Carpeta del juego",
                      value: store.containerGame.map { "\($0.uppercased()) LISTA" } ?? "SIN ABRIR",
                      on: store.containerGame != nil)
            statusRow("Parches activos", value: "\(store.activePatches)", on: store.activePatches > 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PanelTheme.stroke, lineWidth: 1)
        )
    }

    private func statusRow(_ title: String, value: String, on: Bool) -> some View {
        HStack(spacing: 9) {
            Circle()
                .fill(on ? PanelTheme.online : PanelTheme.textSecondary.opacity(0.5))
                .frame(width: 7, height: 7)
                .shadow(color: on ? PanelTheme.online : .clear, radius: 4)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(PanelTheme.textPrimary)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                .kerning(0.5)
                .foregroundStyle(on ? PanelTheme.online : PanelTheme.textSecondary)
        }
    }

    // MARK: - Accesos

    private func shortcutButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .bold))
                Text(title)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .kerning(0.5)
            }
            .foregroundStyle(PanelTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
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
}

#Preview {
    PanelHomeView()
        .environmentObject(PanelStore())
}
