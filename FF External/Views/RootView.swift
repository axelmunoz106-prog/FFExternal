//
//  RootView.swift
//  FF External
//

import SwiftUI

struct RootView: View {
    @StateObject private var store = PanelStore()
    @State private var showSplash = true

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            if showSplash {
                SplashView()
                    .transition(.opacity)
            } else {
                PanelHomeView()
                    .transition(.opacity)
            }
        }
        .environmentObject(store)
        .preferredColorScheme(.dark)
        .task {
            store.start()
            try? await Task.sleep(for: .milliseconds(1200))
            withAnimation(.easeInOut(duration: 0.25)) {
                showSplash = false
            }
        }
    }
}

#Preview {
    RootView()
}
