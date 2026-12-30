//
//  SplashView.swift
//  FF External
//
//  Pantalla de entrada: marca, "gratis" y la barra de carga.
//

import SwiftUI

struct SplashView: View {
    @State private var sweep = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(PanelTheme.accent.opacity(0.16))
                        .frame(width: 64, height: 64)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(PanelTheme.accentLight)
                }
                .shadow(color: PanelTheme.accent.opacity(0.4), radius: 18)

                Text("FF EXTERNAL")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .kerning(2)
                    .foregroundStyle(PanelTheme.textPrimary)

                Text("Panel externo para Free Fire · gratis")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 176, height: 4)
                    Capsule()
                        .fill(PanelTheme.accent)
                        .frame(width: sweep ? 132 : 44, height: 4)
                        .shadow(color: PanelTheme.accent.opacity(0.7), radius: 6)
                }
                .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: sweep)
                .padding(.top, 4)
            }
            .padding(.vertical, 30)
            .padding(.horizontal, 30)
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

            Text("Sin licencia · sin cuenta · sin pagos")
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
