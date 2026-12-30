//
//  InjectingOverlay.swift
//  FF External
//
//  Ventana "INJETANDO" con la barra de progreso, como en el panel original.
//

import SwiftUI

struct InjectingOverlay: View {
    let progress: Double

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(PanelTheme.accent.opacity(0.16))
                        .frame(width: 44, height: 44)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(PanelTheme.accentLight)
                }

                Text("INJETANDO")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .kerning(1.4)
                    .foregroundStyle(PanelTheme.textPrimary)

                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(PanelTheme.accent)
                    .frame(width: 150)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(PanelTheme.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(PanelTheme.accent.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: PanelTheme.accent.opacity(0.3), radius: 22)
        }
    }
}

#Preview {
    ZStack {
        PanelTheme.background.ignoresSafeArea()
        InjectingOverlay(progress: 0.55)
    }
}
