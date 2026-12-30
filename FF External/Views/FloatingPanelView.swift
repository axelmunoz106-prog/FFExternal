//
//  FloatingPanelView.swift
//  FF External
//
//  Modo flutuante: la ventana del panel encima de la partida y la tira de
//  botones deslizable, tal como se ve sobre Free Fire en el video.
//

import SwiftUI

struct FloatingPanelView: View {
    @EnvironmentObject private var store: PanelStore
    @Environment(\.dismiss) private var dismiss
    @State private var drag: CGSize = .zero

    var body: some View {
        ZStack {
            backdrop
            window
            strip
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Fondo

    private var backdrop: some View {
        ZStack {
            Color(red: 0.028, green: 0.028, blue: 0.045).ignoresSafeArea()
            VStack(spacing: 10) {
                Image(systemName: "scope")
                    .font(.system(size: 72, weight: .thin))
                    .foregroundStyle(.white.opacity(0.05))
                Text("FREE FIRE")
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .kerning(5)
                    .foregroundStyle(.white.opacity(0.06))
            }
        }
    }

    // MARK: - Ventana flotante

    private var window: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FUNÇÕES EXTERNAL")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .kerning(0.6)
                    .foregroundStyle(PanelTheme.textPrimary)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }

            ForEach(visibleFunctions) { function in
                compactRow(function)
            }

            Text("Arrastra la ventana · \(store.enabled.count) activas")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary.opacity(0.7))
        }
        .padding(14)
        .frame(width: 260, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(PanelTheme.surface.opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(PanelTheme.accent.opacity(0.4), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
        .offset(drag)
        .gesture(
            DragGesture()
                .onChanged { drag = $0.translation }
        )
    }

    /// Muestra las funciones activas; si no hay ninguna, las primeras de la lista.
    private var visibleFunctions: [PanelFunction] {
        let active = store.functions.filter { store.enabled.contains($0.id) }
        return Array((active.isEmpty ? store.functions : active).prefix(5))
    }

    private func compactRow(_ function: PanelFunction) -> some View {
        let isOn = store.enabled.contains(function.id)
        return HStack(spacing: 8) {
            Image(systemName: function.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isOn ? Color.white : PanelTheme.accent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(PanelTheme.accent.opacity(isOn ? 0.4 : 0.14)))
            Text(function.short)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(isOn ? PanelTheme.textPrimary : PanelTheme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            PanelSwitch(isOn: isOn) { store.toggle(function) }
        }
    }

    // MARK: - Tira deslizable

    private var strip: some View {
        VStack {
            Spacer()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.functions) { function in
                        pill(function)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
            .background(Color.black.opacity(0.62))
            .overlay(alignment: .top) {
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func pill(_ function: PanelFunction) -> some View {
        let isOn = store.enabled.contains(function.id)
        return Button {
            store.toggle(function)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: function.symbol)
                    .font(.system(size: 9, weight: .bold))
                Text(function.short)
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .kerning(0.4)
                    .lineLimit(1)
            }
            .foregroundStyle(isOn ? Color.white : PanelTheme.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Capsule().fill(isOn ? PanelTheme.accent : PanelTheme.surface))
            .overlay(
                Capsule().stroke(isOn ? Color.white.opacity(0.25) : PanelTheme.stroke, lineWidth: 1)
            )
            .shadow(color: isOn ? PanelTheme.accent.opacity(0.5) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.18), value: isOn)
    }
}

#Preview {
    FloatingPanelView()
        .environmentObject(PanelStore())
}
