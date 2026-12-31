//
//  InjectorView.swift
//  FF External
//
//  AIMBODY: pantalla de nuestro propio inyector. Lista los mods de
//  aimbody/config.json para el juego elegido y cada uno se activa o se quita
//  con su interruptor. Al activarlo se baja el archivo y se escribe en la
//  carpeta del juego guardando el original; al apagarlo se restaura.
//

import SwiftUI

struct InjectorView: View {
    let onClose: () -> Void

    @StateObject private var injector = InjectorStore()

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    gameSelector

                    if let message = injector.loadMessage {
                        Text(message)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(PanelTheme.accentLight)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let status = injector.status {
                        Text(status)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(PanelTheme.online)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    let list = injector.mods(for: injector.game)
                    if list.isEmpty {
                        emptyCard
                    } else {
                        ForEach(list) { mod in
                            modCard(mod)
                        }
                    }

                    refreshButton
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 26)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            await injector.refresh()
        }
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("AIMBODY")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.textPrimary)
                Text("Nuestro inyector · mods para Free Fire y Free Fire MAX, sin licencia")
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

    // MARK: - Juego

    private var gameSelector: some View {
        HStack(spacing: 8) {
            ForEach(InjectorGame.allCases) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        injector.game = option
                    }
                } label: {
                    Text(option.title)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .kerning(0.7)
                        .foregroundStyle(injector.game == option ? .white : PanelTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(injector.game == option ? PanelTheme.accent : PanelTheme.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(PanelTheme.accent.opacity(injector.game == option ? 0 : 0.35), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Mods

    private var emptyCard: some View {
        Text("No hay mods para este juego.")
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(PanelTheme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PanelTheme.surface)
            )
    }

    private func modCard(_ mod: InjectorMod) -> some View {
        let active = injector.isInstalled(mod)
        let busy = injector.isBusy(mod)
        let failure = injector.failure(for: mod)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(PanelTheme.surfaceRaised)
                        .frame(width: 42, height: 42)
                    Image(systemName: Self.symbol(for: mod.id))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(active ? PanelTheme.online : PanelTheme.accentLight)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(mod.name)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .kerning(0.4)
                        .foregroundStyle(PanelTheme.textPrimary)
                    Text(mod.desc)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor(active: active, busy: busy, failure: failure))
                            .frame(width: 6, height: 6)
                        Text(statusText(active: active, busy: busy, failure: failure))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .kerning(0.7)
                            .foregroundStyle(statusColor(active: active, busy: busy, failure: failure))
                    }
                }

                Spacer(minLength: 4)

                Toggle("", isOn: Binding(
                    get: { active },
                    set: { _ in
                        Task { await injector.toggle(mod) }
                    }
                ))
                .labelsHidden()
                .tint(PanelTheme.accent)
                .disabled(busy)
            }

            if let failure {
                Text(failure)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(PanelTheme.accentLight)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(active ? PanelTheme.online.opacity(0.55) : PanelTheme.stroke, lineWidth: 1)
        )
    }

    private func statusText(active: Bool, busy: Bool, failure: String?) -> String {
        if busy { return "APLICANDO…" }
        if failure != nil { return "ERROR" }
        return active ? "ACTIVO" : "LISTO"
    }

    private func statusColor(active: Bool, busy: Bool, failure: String?) -> Color {
        if busy { return PanelTheme.accentLight }
        if failure != nil { return PanelTheme.accentLight }
        return active ? PanelTheme.online : PanelTheme.textSecondary
    }

    private static func symbol(for id: String) -> String {
        switch id {
        case "aimbody": return "scope"
        case "headshot": return "scope"
        case "neck": return "dot.scope"
        case "drag": return "sparkles"
        case "mordecai": return "tshirt.fill"
        case "rayos": return "flame.fill"
        case "blood": return "drop.fill"
        default: return "cube.fill"
        }
    }

    // MARK: - Piezas

    private var refreshButton: some View {
        Button {
            Task { await injector.refresh() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: injector.isRefreshing ? "arrow.triangle.2.circlepath" : "arrow.clockwise")
                    .font(.system(size: 11, weight: .bold))
                Text(injector.isRefreshing ? "RECARGANDO…" : "RECARGAR LISTA")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .kerning(0.6)
            }
            .foregroundStyle(PanelTheme.accentLight)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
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
        .disabled(injector.isRefreshing)
    }

    private var footer: some View {
        Text("Cada mod reemplaza un archivo del juego y guarda el original dentro de la app: apaga el interruptor para dejarlo como estaba. Cierra el juego antes de activar o quitar uno. Solo puede haber un mod activo por archivo.")
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(PanelTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 2)
    }
}

#Preview {
    InjectorView(onClose: {})
}
