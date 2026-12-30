//
//  ModeGateView.swift
//  FF External
//
//  "ELIGE TU MODO DE JUEGO": antes de mostrar el catálogo se elige el juego
//  (Free Fire o Free Fire MAX) y si se juega con antena o sin antena. El
//  catálogo se filtra con eso (sobre todo los AIM).
//

import SwiftUI

struct ModeGateView: View {
    private let onDone: (GameMode) -> Void
    private let onCancel: () -> Void

    @State private var bundleID: String
    @State private var antenna: Bool?

    init(initial: GameMode?,
         onDone: @escaping (GameMode) -> Void,
         onCancel: @escaping () -> Void) {
        self.onDone = onDone
        self.onCancel = onCancel
        _bundleID = State(initialValue: initial?.bundleID ?? "")
        _antenna = State(initialValue: initial.map { $0.antenna })
    }

    private var ready: Bool {
        !bundleID.isEmpty && antenna != nil
    }

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    gameSection
                    antennaSection
                    confirmButton
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Cabecera

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text("ELIGE TU MODO DE JUEGO")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(PanelTheme.surface))
                }
                .buttonStyle(.plain)
            }
            Text("Con esto el catálogo te muestra solo los parches de tu juego y, en AIMBOT, los de tu forma de apuntar.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Juego

    private var gameSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("JUEGO")
            ForEach(GameContainer.games) { game in
                optionCard(title: game.name.uppercased(),
                           subtitle: game.id,
                           symbol: "gamecontroller.fill",
                           selected: bundleID == game.id) {
                    bundleID = game.id
                }
            }
        }
    }

    // MARK: - Antena

    @ViewBuilder
    private var antennaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("¿JUEGAS CON ANTENA?")
            optionCard(title: "CON ANTENA",
                       subtitle: "La antena va pegada al objetivo",
                       symbol: "antenna.radiowaves.left.and.right",
                       selected: antenna == true) {
                antenna = true
            }
            optionCard(title: "SIN ANTENA",
                       subtitle: "Sin antena, a pulso",
                       symbol: "wifi.slash",
                       selected: antenna == false) {
                antenna = false
            }
            Text("Solo verás los AIM de la variante que elijas. Puedes cambiarlo después en el catálogo.")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Piezas

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .bold, design: .rounded))
            .kerning(1)
            .foregroundStyle(PanelTheme.accentLight)
    }

    private func optionCard(title: String,
                            subtitle: String,
                            symbol: String,
                            selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(PanelTheme.accent.opacity(selected ? 0.34 : 0.14))
                        .frame(width: 36, height: 36)
                    Image(systemName: symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(selected ? Color.white : PanelTheme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .kerning(0.6)
                        .foregroundStyle(PanelTheme.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? PanelTheme.accent : PanelTheme.textSecondary.opacity(0.7))
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? PanelTheme.accent.opacity(0.10) : PanelTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? PanelTheme.accent.opacity(0.55) : PanelTheme.stroke, lineWidth: 1)
            )
            .shadow(color: selected ? PanelTheme.accent.opacity(0.20) : .clear, radius: 10)
        }
        .buttonStyle(.plain)
    }

    private var confirmButton: some View {
        Button {
            guard let antenna else { return }
            onDone(GameMode(bundleID: bundleID, antenna: antenna))
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "square.grid.2x2.fill")
                Text("VER CATALOGO")
                    .kerning(1)
            }
            .font(.system(size: 14, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PanelTheme.accent)
            )
            .shadow(color: PanelTheme.accent.opacity(0.45), radius: 16, y: 4)
            .opacity(ready ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!ready)
    }
}

/// Flujo del catálogo: primero el modo de juego (si no está elegido) y después
/// el catálogo ya filtrado. El botón CAMBIAR del catálogo vuelve a esta
/// elección.
struct CatalogGateView: View {
    @StateObject private var store = GameModeStore()
    @State private var editing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            if let mode = store.mode, !editing {
                CatalogView(mode: mode,
                            onChangeMode: { editing = true },
                            onClose: { dismiss() })
            } else {
                ModeGateView(initial: store.mode,
                             onDone: { mode in
                                 store.save(mode)
                                 editing = false
                             },
                             onCancel: {
                                 if store.mode != nil {
                                     editing = false
                                 } else {
                                     dismiss()
                                 }
                             })
            }
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ModeGateView(initial: nil, onDone: { _ in }, onCancel: {})
}
