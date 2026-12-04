import SwiftUI

// Cada paso del registro. Lo que se escribe y se valida está en `ModeloDeRegistro`.

private struct EncabezadoDePaso: View {
    let titulo: String
    var detalle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titulo)
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let detalle {
                Text(detalle)
                    .font(.body)
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
        .padding(.bottom, 8)
    }
}

// MARK: - 1. Datos de acceso

struct PasoDatosDeAcceso: View {
    @Bindable var modelo: ModeloDeRegistro

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            EncabezadoDePaso(titulo: "Completá tu perfil", detalle: "Con estos datos vas a entrar a VARPOWER.")
            AppTextField(label: "Nombre", placeholder: "Ana", text: $modelo.nombre, contentType: .givenName,
                         autocapitalization: .sentences, error: modelo.error(de: .nombre))
                .onChange(of: modelo.nombre) { modelo.revisarCampo(.nombre) }
            AppTextField(label: "Apellido", placeholder: "Pérez", text: $modelo.apellido, contentType: .familyName,
                         autocapitalization: .sentences, error: modelo.error(de: .apellido))
                .onChange(of: modelo.apellido) { modelo.revisarCampo(.apellido) }
            AppTextField(label: "Correo electrónico", placeholder: "nombre@correo.com", text: $modelo.email,
                         keyboard: .emailAddress, contentType: .emailAddress, error: modelo.error(de: .email))
                .onChange(of: modelo.email) { modelo.revisarCampo(.email) }
            VStack(alignment: .leading, spacing: 10) {
                AppTextField(label: "Contraseña", placeholder: "Creá una contraseña", text: $modelo.password,
                             isSecure: true, contentType: .newPassword, error: modelo.error(de: .password))
                    .onChange(of: modelo.password) { modelo.revisarCampo(.password) }
                ListaDeRequisitos(requisitos: modelo.requisitosDeContraseña)
            }
        }
    }
}

// MARK: - 2. Sexo

struct PasoSexo: View {
    @Bindable var modelo: ModeloDeRegistro

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            EncabezadoDePaso(titulo: "¿Cuál es tu sexo?", detalle: "Lo usamos para tu categoría de competencia.")
            HStack(spacing: 12) {
                OpcionDeSexo(simbolo: "figure.stand", etiqueta: "Hombre", seleccionada: !modelo.esMujer) { modelo.esMujer = false }
                OpcionDeSexo(simbolo: "figure.stand.dress", etiqueta: "Mujer", seleccionada: modelo.esMujer) { modelo.esMujer = true }
            }
        }
    }
}

private struct OpcionDeSexo: View {
    let simbolo: String
    let etiqueta: String
    let seleccionada: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: simbolo).font(.largeTitle).accessibilityHidden(true)
                HStack(spacing: 4) {
                    if seleccionada { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                    Text(etiqueta).font(.headline)
                }
            }
            .foregroundStyle(AppTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(seleccionada ? AppTheme.botonPrincipal : AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(seleccionada ? AppTheme.accent : AppTheme.bordeDeCampo, lineWidth: seleccionada ? 2 : 1.5))
        }
        .accessibilityAddTraits(seleccionada ? .isSelected : [])
    }
}

// MARK: - 3. Fecha de nacimiento

struct PasoNacimiento: View {
    @Bindable var modelo: ModeloDeRegistro

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            EncabezadoDePaso(titulo: "¿Cuándo naciste?", detalle: "Elegí el día, el mes y el año en que naciste.")
            DatePicker(
                "Fecha de nacimiento",
                selection: $modelo.fechaDeNacimiento,
                in: Date(timeIntervalSince1970: -2_208_988_800)...modelo.fechaMaximaDeNacimiento,
                displayedComponents: .date
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .environment(\.colorScheme, .dark)
            // La app está en español aunque el iPhone esté en otro idioma: los meses también.
            .environment(\.locale, Locale(identifier: "es"))
            .frame(maxWidth: .infinity)

            VStack(spacing: 4) {
                Text("Tu edad")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
                Text("\(modelo.edad) años")
                    .font(.title.bold())
                    .foregroundStyle(AppTheme.textPrimary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 16)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppTheme.bordeDeCampo, lineWidth: 1.5))
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - 4. Altura y peso

struct PasoAlturaYPeso: View {
    @Bindable var modelo: ModeloDeRegistro

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            EncabezadoDePaso(
                titulo: "Tu altura y tu peso",
                detalle: "Los usamos para tu categoría de peso. Pesate siempre a la misma hora, de preferencia a la mañana."
            )
            VStack(alignment: .leading, spacing: 10) {
                Text("Altura")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textPrimary)
                SelectorSegmentado(
                    titulo: "Unidad de altura",
                    opciones: UnidadDeAltura.allCases,
                    elegida: Binding(get: { modelo.unidadDeAltura }, set: { modelo.cambiarUnidadDeAltura(a: $0) }),
                    etiqueta: \.nombre
                )
                selectorDeAltura
                    .environment(\.colorScheme, .dark)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Unidad de peso")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textPrimary)
                SelectorSegmentado(
                    titulo: "Unidad de peso",
                    opciones: UnidadDePeso.allCases,
                    elegida: Binding(get: { modelo.unidadDePeso }, set: { modelo.cambiarUnidadDePeso(a: $0) }),
                    etiqueta: \.nombre
                )
                AppTextField(label: "Peso actual", placeholder: modelo.unidadDePeso == .kilos ? "70" : "154",
                             text: $modelo.pesoTexto, keyboard: .decimalPad, sufijo: modelo.unidadDePeso.abreviatura,
                             error: modelo.error(de: .peso))
                    .onChange(of: modelo.pesoTexto) { modelo.revisarCampo(.peso) }
                Text(modelo.ayudaDelRangoDePeso)
                    .font(.footnote)
                    .foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var selectorDeAltura: some View {
        switch modelo.unidadDeAltura {
        case .centimetros:
            Picker("Altura en centímetros", selection: $modelo.alturaEnCm) {
                ForEach(Medidas.rangoDeAlturaCm, id: \.self) { Text("\($0) cm").tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(height: 130)
        case .piesYPulgadas:
            HStack(spacing: 0) {
                Picker("Pies", selection: $modelo.pies) {
                    ForEach(3...8, id: \.self) { Text("\($0) pies").tag($0) }
                }
                .pickerStyle(.wheel)
                Picker("Pulgadas", selection: $modelo.pulgadas) {
                    ForEach(0...11, id: \.self) { Text("\($0) pulg").tag($0) }
                }
                .pickerStyle(.wheel)
            }
            .frame(height: 130)
        }
    }
}

// MARK: - 5. Mejores levantamientos (se puede omitir)

struct PasoMejoresLevantamientos: View {
    @Bindable var modelo: ModeloDeRegistro

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            EncabezadoDePaso(
                titulo: "Mejores levantamientos",
                detalle: "Cargá tus máximos de una repetición. Es opcional: podés omitir este paso."
            )
            VStack(alignment: .leading, spacing: 10) {
                Text("Unidad de peso")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textPrimary)
                SelectorSegmentado(
                    titulo: "Unidad de peso",
                    opciones: UnidadDePeso.allCases,
                    elegida: Binding(get: { modelo.unidadDePeso }, set: { modelo.cambiarUnidadDePeso(a: $0) }),
                    etiqueta: \.nombre
                )
            }
            FilaDeLevantamiento(nombre: "Sentadilla", detalle: "Máximo de una repetición", unidad: modelo.unidadDePeso,
                                texto: $modelo.sentadillaTexto, error: modelo.error(de: .sentadilla))
                .onChange(of: modelo.sentadillaTexto) { modelo.revisarCampo(.sentadilla) }
            FilaDeLevantamiento(nombre: "Peso muerto", detalle: "Convencional o sumo", unidad: modelo.unidadDePeso,
                                texto: $modelo.pesoMuertoTexto, error: modelo.error(de: .pesoMuerto))
                .onChange(of: modelo.pesoMuertoTexto) { modelo.revisarCampo(.pesoMuerto) }
            FilaDeLevantamiento(nombre: "Press de banca", detalle: "Máximo de una repetición", unidad: modelo.unidadDePeso,
                                texto: $modelo.bancaTexto, error: modelo.error(de: .banca))
                .onChange(of: modelo.bancaTexto) { modelo.revisarCampo(.banca) }
        }
    }
}

private struct FilaDeLevantamiento: View {
    let nombre: String
    let detalle: String
    let unidad: UnidadDePeso
    @Binding var texto: String
    var error: String?

    @FocusState private var enfocado: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(nombre)
                        .font(.headline)
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(detalle)
                        .font(.footnote)
                        .foregroundStyle(AppTheme.textSecondary)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    TextField(nombre, text: $texto, prompt: Text("—").foregroundStyle(AppTheme.textoDeAyuda))
                        .keyboardType(.decimalPad)
                        .focused($enfocado)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(AppTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .frame(width: 90)
                        .frame(minHeight: 44)
                        .background(AppTheme.background)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(colorDelBorde, lineWidth: error != nil || enfocado ? 2 : 1.5))
                        .accessibilityLabel("\(nombre), \(detalle), en \(unidad.nombre.lowercased())")
                    Text(unidad.abreviatura)
                        .foregroundStyle(AppTheme.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(14)
            .background(AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppTheme.bordeDeCampo, lineWidth: 1.5))
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textoDeAcento)
            }
        }
    }

    private var colorDelBorde: Color {
        if error != nil { return AppTheme.accent }
        return enfocado ? AppTheme.textPrimary : AppTheme.bordeDeCampo
    }
}

// MARK: - 6. Sobre vos (se puede omitir)

struct PasoSobreVos: View {
    @Bindable var modelo: ModeloDeRegistro
    @Environment(\.managedObjectContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            EncabezadoDePaso(titulo: "Sobre vos", detalle: "Contanos un poco más.")
            VStack(alignment: .leading, spacing: 10) {
                AppTextField(label: "Nombre de usuario", placeholder: "tu_usuario", text: $modelo.usuario,
                             contentType: .username, error: modelo.error(de: .usuario))
                    .onChange(of: modelo.usuario) { modelo.revisarCampo(.usuario) }
                ListaDeRequisitos(requisitos: modelo.requisitosDeUsuario)
                estadoDelUsuario
            }
            .task(id: modelo.usuario) { await modelo.comprobarUsuario(servicio: AuthService(context: context)) }
            campoDeBio
            selectorDePais
        }
    }

    /// Debajo de los requisitos: si el nombre está libre o ya lo usa otra persona.
    @ViewBuilder
    private var estadoDelUsuario: some View {
        switch modelo.disponibilidadDeUsuario {
        case .sinComprobar:
            EmptyView()
        case .comprobando:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).tint(AppTheme.textSecondary)
                Text("Comprobando disponibilidad…")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.textSecondary)
            }
        case .disponible:
            Label("@\(modelo.usuario) está disponible", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.medium))
                .foregroundStyle(AppTheme.veredictoValido)
        case .ocupado:
            Label("@\(modelo.usuario) ya está en uso. Probá con otro.", systemImage: "exclamationmark.circle.fill")
                .font(.footnote.weight(.medium))
                .foregroundStyle(AppTheme.textoDeAcento)
        }
    }

    private var campoDeBio: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Presentación (opcional)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.textPrimary)
            TextField("Presentación", text: $modelo.bio, prompt: Text("Contanos sobre vos…").foregroundStyle(AppTheme.textoDeAyuda), axis: .vertical)
                .lineLimit(3...6)
                .foregroundStyle(AppTheme.textPrimary)
                .padding(14)
                .frame(minHeight: 96, alignment: .topLeading)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppTheme.bordeDeCampo, lineWidth: 1.5))
                .onChange(of: modelo.bio) { modelo.limitarBio() }
            Text("\(modelo.bio.count)/\(ModeloDeRegistro.largoMaximoDeBio)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    private var selectorDePais: some View {
        let actual = Pais.todos.first { $0.codigo == modelo.nacionalidad }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Nacionalidad")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppTheme.textPrimary)
            Menu {
                Picker("Nacionalidad", selection: $modelo.nacionalidad) {
                    ForEach(Pais.todos) { pais in Text("\(pais.bandera) \(pais.nombre)").tag(pais.codigo) }
                }
            } label: {
                HStack {
                    Text("\(actual?.bandera ?? "") \(actual?.nombre ?? "Elegir")")
                        .foregroundStyle(AppTheme.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .foregroundStyle(AppTheme.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(AppTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(AppTheme.bordeDeCampo, lineWidth: 1.5))
            }
            .environment(\.colorScheme, .dark)
            .accessibilityLabel("Nacionalidad")
            .accessibilityValue(actual?.nombre ?? "")
        }
    }
}
