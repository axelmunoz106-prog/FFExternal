//
//  PanelHomeView.swift
//  FF External
//
//  Pantalla principal del panel: la lista "FUNÇÕES EXTERNAL" con sus 16
//  interruptores, la cabecera INJECTOR y el pie con el estado de la conexión
//  con el juego.
//

import SwiftUI

struct PanelHomeView: View {
    @EnvironmentObject private var store: PanelStore
    @State private var showFloating = false
    @State private var showGameAccess = false
    @State private var showPatches = false

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 10) {
                    ForEach(store.functions) { function in
                        FunctionRow(
                            function: function,
                            isOn: store.enabled.contains(function.id),
                            state: store.state(for: function)
                        ) {
                            store.toggle(function)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
            }

            footer
        }
        .background(PanelTheme.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $showFloating) {
            FloatingPanelView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showGameAccess) {
            GameAccessView()
        }
        .sheet(isPresented: $showPatches) {
            PatchesView()
        }
    }

    // MARK: - Cabecera

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("FUNÇÕES EXTERNAL")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.textPrimary)
                Spacer()
                Text("\(store.functions.count)")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.accent)
            }

            Text("Cada opção explica de forma clara o que ela faz.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PanelTheme.textSecondary)

            HStack(spacing: 6) {
                Circle()
                    .fill(PanelTheme.accent)
                    .frame(width: 6, height: 6)
                    .shadow(color: PanelTheme.accent, radius: 4)
                Text("INJECTOR")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.accentLight)
                Spacer()
                Text("\(store.enabled.count)/\(store.functions.count)")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(PanelTheme.textSecondary)
            }
            .padding(.top, 10)
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    // MARK: - Pie

    private var footer: some View {
        VStack(spacing: 10) {
            if store.phase == .active {
                connectedBar
            } else {
                if store.phase == .ready {
                    Text(store.isDemo
                         ? "Modo demo: el panel imita la lectura de memoria del juego."
                         : "Abre Free Fire (el normal) y el panel se le pega solo.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PanelTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                connectButton
            }

            HStack(spacing: 10) {
                Button {
                    showGameAccess = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("CARPETA DEL JUEGO")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .kerning(0.6)
                    }
                    .foregroundStyle(PanelTheme.textPrimary)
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

                Button {
                    showPatches = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("PARCHES")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .kerning(0.6)
                    }
                    .foregroundStyle(PanelTheme.textPrimary)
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
            }

            HStack(spacing: 6) {
                Text(store.isDemo ? "Demo local · sin juego" : "External · task port de Free Fire")
                Button(store.isDemo ? "usar juego" : "probar en demo") {
                    store.toggleDemo()
                }
                .foregroundStyle(PanelTheme.accent)
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(PanelTheme.textSecondary.opacity(0.7))
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(PanelTheme.background)
    }

    private var connectButton: some View {
        Button {
            store.retry()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "bolt.fill")
                Text("CONECTAR AL JUEGO")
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
        }
        .buttonStyle(.plain)
    }

    private var connectedBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(PanelTheme.online)
                    .frame(width: 8, height: 8)
                    .shadow(color: PanelTheme.online, radius: 5)
                Text("CONECTADO")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.textPrimary)
                Text((store.gameName ?? "FREE FIRE").uppercased())
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                showFloating = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "pip.enter")
                        .font(.system(size: 12, weight: .bold))
                    Text("MODO FLUTUANTE")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .kerning(0.6)
                }
                .foregroundStyle(PanelTheme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Capsule().fill(PanelTheme.surfaceRaised))
                .overlay(Capsule().stroke(PanelTheme.accent.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }
}

#Preview {
    PanelHomeView()
        .environmentObject(PanelStore())
}
