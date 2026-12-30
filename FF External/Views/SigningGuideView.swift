//
//  SigningGuideView.swift
//  FF External
//
//  Pantalla de ayuda "GUÍA DE FIRMA": cómo firmar el IPA con un App ID
//  explícito que incluya el App Group, cómo saber si la firma lo trae y qué
//  hacer si la app avisa que falta.
//

import SwiftUI
import UIKit

struct SigningGuideView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copied: String?

    private let bundleID = "com.ffexternal.app"
    private let groupID = GameContainer.appGroup

    var body: some View {
        ZStack {
            PanelTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    card(number: nil, title: "POR QUÉ HACE FALTA") {
                        bodyText("Para abrir la carpeta de Free Fire, la app usa el escape worse_query, que pasa por el contenedor de un App Group. Si la firma no trae ese App Group, iOS no se lo entrega a la app y la búsqueda de la carpeta falla con el aviso «La firma no trae el App Group».")
                    }

                    card(number: 1, title: "LO QUE TIENE QUE LLEVAR LA FIRMA") {
                        copyRow(label: "BUNDLE ID (EXPLÍCITO, SIN COMODÍN)", value: bundleID)
                        copyRow(label: "APP GROUP", value: groupID)
                        copyRow(label: "ENTITLEMENT", value: "com.apple.security.application-groups")
                        bodyText("El App ID tiene que ser exactamente \(bundleID); con un comodín del tipo \(bundleID).* iOS no reconoce el grupo y la app no puede pedir el permiso.")
                    }

                    card(number: 2, title: "EN TU CUENTA DE DESARROLLADOR (DE PAGO)") {
                        bullet("Entra en developer.apple.com → Certificates, Identifiers & Profiles → Identifiers y crea un App ID explícito con el bundle ID \(bundleID).")
                        bullet("En ese App ID marca la capacidad App Groups y guarda. Después crea el grupo \(groupID) y asígnalo a ese App ID.")
                        bullet("Ve a Profiles → + → Ad Hoc → el App ID \(bundleID) → tu certificado → marca tu iPhone (registra su UDID si no aparece) → Genera y descarga el .mobileprovision.")
                        bullet("Ten a mano tu certificado (.p12 y su contraseña) para importarlo en ESign.")
                        bodyText("Con un Apple ID gratuito normalmente no se puede activar App Groups; por eso va con tu cuenta de pago.")
                    }

                    card(number: 3, title: "EN ESIGN") {
                        bullet("Importa en ESign el .p12 (certificado) y el .mobileprovision (perfil) que acabas de crear.")
                        bullet("Importa el IPA del panel: FFExternal-panel.ipa, el artefacto que arma GitHub Actions.")
                        bullet("Entra en Firmar, elige ese certificado y su perfil (tiene que ser el del App ID con App Groups).")
                        bullet("Si tu versión de ESign muestra los permisos (entitlements), comprueba que aparezca com.apple.security.application-groups con \(groupID). El IPA ya trae el archivo archived-expanded-entitlements.xcent con ese permiso.")
                        bullet("Firma e instala la app en el iPhone.")
                        bodyText("Alternativa en computadora: Sideloadly con la misma cuenta de pago y un perfil que incluya el App Group.")
                    }

                    card(number: 4, title: "SI COMPRASTE EL CERTIFICADO (MUACERT U OTRO)") {
                        bullet("Estos certificados ya vienen con los permisos configurados (incluido App Groups) y el perfil se genera en la web del vendedor al registrar el UDID de tu iPhone: no tienes que crear nada en developer.apple.com.")
                        bullet("En ESign importa el .p12 y el .mobileprovision que te dieron, importa FFExternal-panel.ipa y firma con ese perfil.")
                        bullet("No hace falta tocar el App Group: la app detecta el que traiga la firma (primero busca \(groupID) y, si no está, usa el que venga en el perfil) y con ese pide el permiso.")
                        bullet("Si la app avisa que falta el App Group, ese perfil no lo incluye: pide al vendedor un perfil con App Groups activado.")
                    }

                    card(number: 5, title: "CÓMO SABER SI LA FIRMA LO TRAE") {
                        bullet("En la app: abre CARPETA y toca BUSCAR CARPETA. Si falta el App Group sale el aviso con ese nombre; si lo trae, la búsqueda pasa a listar las carpetas del teléfono.")
                        bullet("Antes de instalar: revisa el perfil en ESign o en la computadora y comprueba que aparezca com.apple.security.application-groups con \(groupID).")
                        bullet("Recuerda que el escape funciona en iOS 26.0 – 27.2; fuera de esas versiones el error que sale es otro.")
                    }

                    card(number: 6, title: "SI LA APP DICE QUE FALTA EL APP GROUP") {
                        bullet("Comprueba que el perfil que usaste al firmar sea de \(bundleID) (no comodín) y que su App ID tenga App Groups con \(groupID) asignado.")
                        bullet("Si cambiaste el perfil después de firmar, vuelve a firmar el IPA con el nuevo y reinstala.")
                        bullet("Mira que ESign no haya descartado los permisos del IPA: si te deja elegir, que quede com.apple.security.application-groups con \(groupID).")
                        bullet("Desinstala la app anterior, instala la nueva firmada y repite BUSCAR CARPETA.")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("GUÍA DE FIRMA")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(PanelTheme.textPrimary)
                Text("Cómo firmar el IPA con el App Group para que la app pueda entrar a la carpeta del juego.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(PanelTheme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(PanelTheme.surface))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Piezas

    private func card<Content: View>(number: Int?, title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let number {
                    Text("\(number)")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(PanelTheme.accent))
                }
                Text(title)
                    .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                    .kerning(1)
                    .foregroundStyle(PanelTheme.accentLight)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PanelTheme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }

    private func bodyText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(PanelTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(PanelTheme.accent.opacity(0.75))
                .frame(width: 5, height: 5)
                .padding(.top, 5)
            bodyText(text)
        }
    }

    private func copyRow(label: String, value: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                    .kerning(0.5)
                    .foregroundStyle(PanelTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(value)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(PanelTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 4)
            Button {
                UIPasteboard.general.string = value
                copied = value
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copied == value ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: .bold))
                    Text(copied == value ? "COPIADO" : "COPIAR")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .kerning(0.5)
                }
                .foregroundStyle(copied == value ? PanelTheme.online : PanelTheme.accentLight)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(PanelTheme.surfaceRaised))
                .overlay(Capsule().stroke(PanelTheme.accent.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PanelTheme.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PanelTheme.stroke, lineWidth: 1))
    }
}

#Preview {
    SigningGuideView()
}
