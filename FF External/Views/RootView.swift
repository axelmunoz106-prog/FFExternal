//
//  RootView.swift
//  FF External
//

import SwiftUI

struct RootView: View {
    @StateObject private var store = PanelStore()

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            switch store.phase {
            case .checking:
                SplashView()
                    .transition(.opacity)
            case .ready, .injecting, .active:
                PanelHomeView()
                    .transition(.opacity)
            }

            if store.phase == .injecting {
                InjectingOverlay(progress: store.injectionProgress)
                    .transition(.opacity)
            }
        }
        .environmentObject(store)
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.25), value: store.phase == .checking)
        .task {
            await store.verifyLogin()
        }
    }
}

extension PanelPhase: Equatable {}

#Preview {
    RootView()
}
