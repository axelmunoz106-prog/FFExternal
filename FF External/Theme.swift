//
//  Theme.swift
//  FF External
//
//  Paleta y medidas del panel: fondo casi negro, tarjetas oscuras y
//  acento violeta con brillo.
//

import SwiftUI

enum PanelTheme {
    static let background = Color(red: 0.027, green: 0.027, blue: 0.047)
    static let surface = Color(red: 0.086, green: 0.086, blue: 0.125)
    static let surfaceRaised = Color(red: 0.118, green: 0.118, blue: 0.165)
    static let stroke = Color.white.opacity(0.07)

    static let accent = Color(red: 0.545, green: 0.361, blue: 0.965)
    static let accentLight = Color(red: 0.729, green: 0.643, blue: 0.996)
    static let online = Color(red: 0.29, green: 0.87, blue: 0.50)

    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.55, green: 0.56, blue: 0.63)
}
