//
//  FunctionRow.swift
//  FF External
//
//  Fila de una función: icono, título, descripción, estado (APLICANDO /
//  APLICADO) e interruptor violeta.
//

import SwiftUI

struct FunctionRow: View {
    let function: PanelFunction
    let isOn: Bool
    let state: ApplyState
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(PanelTheme.accent.opacity(isOn ? 0.34 : 0.14))
                    .frame(width: 36, height: 36)
                Image(systemName: function.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isOn ? Color.white : PanelTheme.accent)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top, spacing: 6) {
                    Text(function.title)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(PanelTheme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if state != .idle {
                        stateBadge
                    }
                }
                Text(function.subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            PanelSwitch(isOn: isOn, action: action)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isOn ? PanelTheme.accent.opacity(0.10) : PanelTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isOn ? PanelTheme.accent.opacity(0.55) : PanelTheme.stroke, lineWidth: 1)
        )
        .shadow(color: isOn ? PanelTheme.accent.opacity(0.22) : .clear, radius: 10)
        .animation(.easeInOut(duration: 0.2), value: isOn)
        .animation(.easeInOut(duration: 0.2), value: state)
    }

    @ViewBuilder
    private var stateBadge: some View {
        switch state {
        case .applying:
            Text("APLICANDO")
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .kerning(0.4)
                .foregroundStyle(PanelTheme.accentLight)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Capsule().stroke(PanelTheme.accent.opacity(0.6), lineWidth: 1))
        case .applied:
            Text("APLICADO")
                .font(.system(size: 8, weight: .heavy, design: .rounded))
                .kerning(0.4)
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(PanelTheme.accent))
        case .idle:
            EmptyView()
        }
    }
}

struct PanelSwitch: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Capsule()
                    .fill(isOn ? PanelTheme.accent : Color.white.opacity(0.10))
                    .frame(width: 50, height: 30)
                    .overlay(
                        Capsule()
                            .stroke(isOn ? Color.white.opacity(0.18) : PanelTheme.stroke, lineWidth: 1)
                    )
                Circle()
                    .fill(Color.white)
                    .frame(width: 24, height: 24)
                    .offset(x: isOn ? 10 : -10)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            }
            .shadow(color: isOn ? PanelTheme.accent.opacity(0.55) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isOn)
        .frame(width: 56, height: 44)
        .accessibilityLabel(Text(isOn ? "Activado" : "Desactivado"))
    }
}

#Preview {
    ZStack {
        PanelTheme.background.ignoresSafeArea()
        VStack(spacing: 10) {
            FunctionRow(function: PanelCatalog.functions[0], isOn: true, state: .applied) {}
            FunctionRow(function: PanelCatalog.functions[1], isOn: true, state: .applying) {}
            FunctionRow(function: PanelCatalog.functions[2], isOn: false, state: .idle) {}
        }
        .padding()
    }
}
