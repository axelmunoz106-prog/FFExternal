//
//  SplashView.swift
//  FF External
//
//  Pantalla de verificación de acceso que se ve al abrir el panel.
//

import SwiftUI

struct SplashView: View {
    @State private var sweep = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 16) {
                Capsule()
                    .fill(PanelTheme.stroke)
                    .frame(width: 120, height: 5)

                Text("VERIFICANDO LOGIN")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .kerning(1.2)
                    .foregroundStyle(PanelTheme.textPrimary)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 176, height: 4)
                    Capsule()
                        .fill(PanelTheme.accent)
                        .frame(width: sweep ? 132 : 44, height: 4)
                        .shadow(color: PanelTheme.accent.opacity(0.7), radius: 6)
                }
                .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: sweep)

                Text("Aguarde alguns segundos")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
            }
            .padding(.vertical, 28)
            .padding(.horizontal, 26)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(PanelTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(PanelTheme.accent.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: PanelTheme.accent.opacity(0.22), radius: 26)

            Spacer()

            Text("FF External · demo del panel")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary.opacity(0.55))
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 24)
        .onAppear { sweep = true }
    }
}

#Preview {
    ZStack {
        PanelTheme.background.ignoresSafeArea()
        SplashView()
    }
}
