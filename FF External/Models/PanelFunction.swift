//
//  PanelFunction.swift
//  FF External
//
//  Una función del panel, tal como se ve en la lista "FUNÇÕES EXTERNAL":
//  título en mayúsculas, una descripción corta y su interruptor.
//

import Foundation

struct PanelFunction: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let short: String
    let symbol: String
}

enum PanelCatalog {
    /// Las 16 funciones del panel del video. Los nombres son los que se
    /// alcanzan a leer en el video; los que faltan se reemplazan cuando
    /// saquemos la lista real del external que compartas.
    static let functions: [PanelFunction] = [
        PanelFunction(id: "bala-magica-antena", title: "BALA MAGICA + ANTENA DEDO ESQUERDO",
                      subtitle: "Bala mágica com antena", short: "BALA MAGICA", symbol: "bolt.fill"),
        PanelFunction(id: "hs-alto-tornozelo", title: "HS ALTO + ANTENA TORNOZELO",
                      subtitle: "HS alto com antena", short: "HS ALTO", symbol: "arrow.up.to.line"),
        PanelFunction(id: "hs-peito", title: "HS PEITO",
                      subtitle: "HS peito base", short: "HS PEITO", symbol: "scope"),
        PanelFunction(id: "hs-peito-antena", title: "HS PEITO + ANTENA",
                      subtitle: "HS peito com antena na mão", short: "HS PEITO + ANTENA", symbol: "target"),
        PanelFunction(id: "hs-peito-antena-v2", title: "HS PEITO + ANTENA V2",
                      subtitle: "Uma versão melhorada", short: "HS PEITO + ANTENA V2", symbol: "target"),
        PanelFunction(id: "hs-peito-v2", title: "HS PEITO V2",
                      subtitle: "Versão melhorada do HS", short: "HS PEITO V2", symbol: "scope"),
        PanelFunction(id: "hs-pescoco", title: "HS PESCOÇO",
                      subtitle: "HS pescoço light", short: "HS PESCOÇO", symbol: "dot.circle.and.hand.point.up.left.fill"),
        PanelFunction(id: "hs-pescoco-antena", title: "HS PESCOÇO + ANTENA",
                      subtitle: "HS pescoço com antena", short: "HS PESCOÇO + ANTENA", symbol: "dot.radiowaves.left.and.right"),
        PanelFunction(id: "auto-headshot", title: "AUTO HEADSHOT",
                      subtitle: "Headshot automático", short: "AUTO HEADSHOT", symbol: "flame.fill"),
        PanelFunction(id: "aimbot-suave", title: "AIMBOT SUAVE",
                      subtitle: "Mira assistida sem travamentos", short: "AIMBOT", symbol: "gyroscope"),
        PanelFunction(id: "esp-box", title: "ESP BOX",
                      subtitle: "Marcadores sobre los enemigos", short: "ESP BOX", symbol: "viewfinder.rectangular"),
        PanelFunction(id: "mira-magnetica", title: "MIRA MAGNETICA",
                      subtitle: "A mira puxa para o alvo", short: "MIRA MAGNETICA", symbol: "location.north.fill"),
        PanelFunction(id: "antena-aerea", title: "ANTENA AEREA",
                      subtitle: "Antena aérea", short: "ANTENA AEREA", symbol: "antenna.radiowaves.left.and.right"),
        PanelFunction(id: "bala-magica-v2", title: "BALA MAGICA V2",
                      subtitle: "Bala mágica aprimorada", short: "BALA MAGICA V2", symbol: "bolt.badge.clock.fill"),
        PanelFunction(id: "troca-rapida", title: "TROCA RAPIDA",
                      subtitle: "Troca rápida de arma", short: "TROCA RAPIDA", symbol: "arrow.left.arrow.right"),
        PanelFunction(id: "sincronizar", title: "SINCRONIZAR",
                      subtitle: "Sincroniza as funções com o jogo", short: "SINCRONIZAR", symbol: "arrow.triangle.2.circlepath"),
    ]
}
