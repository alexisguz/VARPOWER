import SwiftUI

/// Lista de condiciones que se van tildando mientras la persona escribe (contraseña, nombre de usuario).
struct ListaDeRequisitos: View {
    let requisitos: [ValidationService.Requisito]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(requisitos) { requisito in
                HStack(spacing: 8) {
                    Image(systemName: requisito.cumplido ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(requisito.cumplido ? AppTheme.veredictoValido : AppTheme.textoDeAyuda)
                        .accessibilityHidden(true)
                    Text(requisito.texto)
                        .font(.footnote)
                        .foregroundStyle(requisito.cumplido ? AppTheme.textPrimary : AppTheme.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(requisito.cumplido ? "Cumplido" : "Pendiente")
            }
        }
    }
}

/// Dos o tres opciones en una fila, la elegida con relleno rojo (como el selector de sexo).
struct SelectorSegmentado<Opcion: Identifiable & Hashable>: View {
    let titulo: String
    let opciones: [Opcion]
    @Binding var elegida: Opcion
    let etiqueta: (Opcion) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(opciones) { opcion in
                let activa = opcion == elegida
                Button { elegida = opcion } label: {
                    Text(etiqueta(opcion))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(activa ? AppTheme.botonPrincipal : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(activa ? .isSelected : [])
            }
        }
        .padding(3)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppTheme.bordeDeCampo, lineWidth: 1.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(titulo)
    }
}
