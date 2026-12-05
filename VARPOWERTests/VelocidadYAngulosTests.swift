import CoreData
import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

// MARK: - Datos sintéticos

/// Un tramo de la trayectoria del disco: dura `duracion` segundos y va de `desde` a `hasta` (altura normalizada) a velocidad constante.
private struct Tramo {
    let duracion: TimeInterval
    let desde: Double
    let hasta: Double

    static func quieto(_ duracion: TimeInterval, en altura: Double) -> Tramo { Tramo(duracion: duracion, desde: altura, hasta: altura) }
}

/// El centro del disco cuadro a cuadro, tal como lo entregaría el seguidor.
private func trayectoria(_ tramos: [Tramo], fps: Double = 60, desde inicio: TimeInterval = 0, confianza: Double = 1) -> [PosicionSeguida] {
    var posiciones: [PosicionSeguida] = []
    var t = inicio
    for tramo in tramos {
        let cuadros = max(Int((tramo.duracion * fps).rounded()), 1)
        for i in 0..<cuadros {
            let avance = Double(i) / Double(cuadros)
            posiciones.append(PosicionSeguida(
                tiempo: t + Double(i) / fps, centroX: 0.5, centroY: tramo.desde + (tramo.hasta - tramo.desde) * avance,
                ancho: 0.06, alto: 0.1, confianza: confianza
            ))
        }
        t += tramo.duracion
    }
    return posiciones
}

/// Diámetro del disco en la imagen: 0,1 del alto. Con 0,45 m reales, 1 unidad de altura = 4,5 m.
private let diametro = 0.1
private let metrosPorUnidad = 0.45 / 0.1

@MainActor
@Suite("Velocidad de la barra")
struct VelocidadDeLaBarraTests {

    // Peso muerto: quieto en el piso, sube 0,15 (0,675 m) en 1,5 s, bloquea y baja.
    private var pesoMuerto: [PosicionSeguida] {
        trayectoria([.quieto(1, en: 0.20), Tramo(duracion: 1.5, desde: 0.20, hasta: 0.35), .quieto(0.5, en: 0.35),
                     Tramo(duracion: 1.5, desde: 0.35, hasta: 0.20), .quieto(0.5, en: 0.20)])
    }

    @Test("Peso muerto: la velocidad media es lo que subió la barra sobre el tiempo, en metros por segundo")
    func pesoMuertoMediaConcentrica() throws {
        let velocidad = try #require(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: pesoMuerto, diametro: diametro))

        // 0,675 m en 1,5 s = 0,45 m/s.
        #expect(abs(velocidad.mediaConcentrica - 0.45) < 0.03)
        #expect(velocidad.pico >= velocidad.mediaConcentrica)
        #expect(velocidad.pico < 0.55)
        // La subida arranca cuando la barra despega (a los 1,0 s) y termina al bloquear (a los 2,5 s).
        #expect(abs(velocidad.inicio - 1.0) < 0.2)
        #expect(abs(velocidad.fin - 2.5) < 0.1)
        #expect(abs(velocidad.recorrido - 0.675) < 0.07)
    }

    @Test("Sentadilla: se mide desde el fondo hasta arriba, no la bajada")
    func sentadilla() throws {
        let posiciones = trayectoria([.quieto(0.5, en: 0.45), Tramo(duracion: 1.2, desde: 0.45, hasta: 0.30), .quieto(0.2, en: 0.30),
                                      Tramo(duracion: 1.0, desde: 0.30, hasta: 0.45), .quieto(0.5, en: 0.45)])

        let velocidad = try #require(MedidorDeVelocidad.medir(.sentadilla, posiciones: posiciones, diametro: diametro))

        // 0,15 × 4,5 = 0,675 m en 1,0 s.
        #expect(abs(velocidad.mediaConcentrica - 0.675) < 0.05)
        #expect(abs(velocidad.inicio - 1.9) < 0.15)
    }

    @Test("Press de banca: la pausa en el pecho no cuenta como parte de la subida")
    func bancaConPausa() throws {
        let posiciones = trayectoria([.quieto(0.5, en: 0.60), Tramo(duracion: 1.0, desde: 0.60, hasta: 0.45), .quieto(1.0, en: 0.45),
                                      Tramo(duracion: 1.2, desde: 0.45, hasta: 0.60), .quieto(0.5, en: 0.60)])

        let velocidad = try #require(MedidorDeVelocidad.medir(.pressBanca, posiciones: posiciones, diametro: diametro))

        // 0,675 m en 1,2 s = 0,5625 m/s. Si se contara la pausa, daría bastante menos.
        #expect(abs(velocidad.mediaConcentrica - 0.5625) < 0.04)
        #expect(velocidad.inicio > 2.4)
    }

    @Test("La velocidad no depende de los cuadros por segundo del video")
    func independienteDelFps() throws {
        let a = try #require(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: pesoMuertoA(fps: 30), diametro: diametro))
        let b = try #require(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: pesoMuertoA(fps: 60), diametro: diametro))

        #expect(abs(a.mediaConcentrica - b.mediaConcentrica) < 0.04)
        #expect(abs(a.mediaConcentrica - 0.45) < 0.05)
    }

    private func pesoMuertoA(fps: Double) -> [PosicionSeguida] {
        trayectoria([.quieto(1, en: 0.20), Tramo(duracion: 1.5, desde: 0.20, hasta: 0.35), .quieto(0.5, en: 0.35)], fps: fps)
    }

    @Test("Un disco más grande en la imagen (cámara más cerca) da la misma velocidad: la escala sale del disco")
    func escalaDelDisco() throws {
        // El doble de cerca: el disco ocupa el doble de la imagen y la barra recorre el doble en la imagen.
        let cerca = trayectoria([.quieto(1, en: 0.20), Tramo(duracion: 1.5, desde: 0.20, hasta: 0.50), .quieto(0.5, en: 0.50)])

        let velocidad = try #require(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: cerca, diametro: 0.2))

        #expect(abs(velocidad.mediaConcentrica - 0.45) < 0.03)
    }

    @Test("Las posiciones con poca confianza no cuentan")
    func ignoraLasDudosas() throws {
        var posiciones = pesoMuerto
        // Diez cuadros de la subida donde el seguidor se fue a cualquier lado, pero sabiendo que no estaba seguro.
        for i in 100..<110 {
            let original = posiciones[i]
            posiciones[i] = PosicionSeguida(tiempo: original.tiempo, centroX: 0.9, centroY: 0.95, ancho: 0.06, alto: 0.1, confianza: 0.05)
        }

        let velocidad = try #require(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: posiciones, diametro: diametro))

        #expect(abs(velocidad.mediaConcentrica - 0.45) < 0.04)
    }

    @Test("Un cuadro suelto mal seguido no cambia la velocidad (la mediana lo descarta)")
    func ignoraUnCuadroSuelto() throws {
        var posiciones = pesoMuerto
        let original = posiciones[120]
        posiciones[120] = PosicionSeguida(tiempo: original.tiempo, centroX: 0.5, centroY: 0.9, ancho: 0.06, alto: 0.1, confianza: 0.9)

        let velocidad = try #require(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: posiciones, diametro: diametro))

        #expect(abs(velocidad.mediaConcentrica - 0.45) < 0.04)
        #expect(velocidad.pico < 0.6)
    }

    @Test("Si la barra casi no se mueve, no hay velocidad que medir")
    func sinMovimiento() {
        let quieta = trayectoria([.quieto(3, en: 0.3)])
        let temblor = trayectoria([Tramo(duracion: 3, desde: 0.30, hasta: 0.31)])

        #expect(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: quieta, diametro: diametro) == nil)
        #expect(MedidorDeVelocidad.medir(.sentadilla, posiciones: temblor, diametro: diametro) == nil)
    }

    @Test("Con muy pocas posiciones, o sin diámetro, no se mide")
    func pocosDatos() {
        let pocas = Array(pesoMuerto.prefix(3))

        #expect(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: pocas, diametro: diametro) == nil)
        #expect(MedidorDeVelocidad.medir(.pesoMuerto, posiciones: pesoMuerto, diametro: 0) == nil)
        #expect(MedidorDeVelocidad.velocidades(pesoMuerto, diametro: 0).isEmpty)
    }

    @Test("Solo se mide dentro del tramo pedido")
    func tramo() throws {
        // Dos subidas: una lenta y una rápida. En el tramo de la segunda, se mide la segunda.
        let dos = trayectoria([.quieto(0.5, en: 0.45), Tramo(duracion: 1.0, desde: 0.45, hasta: 0.30), .quieto(0.5, en: 0.30),
                               Tramo(duracion: 3.0, desde: 0.30, hasta: 0.45), .quieto(0.5, en: 0.45),
                               Tramo(duracion: 1.0, desde: 0.45, hasta: 0.30), .quieto(0.5, en: 0.30),
                               Tramo(duracion: 1.0, desde: 0.30, hasta: 0.45), .quieto(0.5, en: 0.45)])

        let segunda = try #require(MedidorDeVelocidad.medir(.sentadilla, posiciones: dos, diametro: diametro, tramo: 5.5...9.5))

        // 0,675 m en 1,0 s
        #expect(abs(segunda.mediaConcentrica - 0.675) < 0.07)
    }

    @Test("La velocidad en cada instante es positiva al subir, negativa al bajar y casi cero con la barra quieta")
    func velocidadEnCadaInstante() throws {
        let muestras = MedidorDeVelocidad.velocidades(pesoMuerto, diametro: diametro)

        func en(_ tiempo: TimeInterval) throws -> Double {
            try #require(muestras.min { abs($0.tiempo - tiempo) < abs($1.tiempo - tiempo) }).velocidad
        }
        #expect(abs(try en(0.5)) < 0.03)
        #expect(abs(try en(1.75) - 0.45) < 0.05)
        #expect(abs(try en(3.5) + 0.45) < 0.05)
    }

    @Test("El recorrido de la barra: lo hecho hasta un instante, y el punto más cercano")
    func recorrido() throws {
        let recorrido = RecorridoDeLaBarra(pesoMuerto)

        #expect(!recorrido.estaVacio)
        let hastaElSegundo = recorrido.hasta(1)
        #expect(hastaElSegundo.last.map { $0.tiempo <= 1 } == true)
        #expect(hastaElSegundo.count > 50)
        let cerca = try #require(recorrido.cerca(de: 2))
        #expect(abs(cerca.tiempo - 2) < 0.05)
        #expect(recorrido.cerca(de: 100) == nil)
    }

    @Test("Con datos reales de banca la velocidad es razonable, y el visor da la misma que se guarda")
    func datosRealesDeBanca() throws {
        let seguimiento = DatosRealesBanca.pausaClara
        let modelo = ModeloDeBancaVisual(seguimiento: seguimiento)
        let velocidad = try #require(modelo.disco?.velocidad)

        // Un press de banca va de decenas de cm/s a poco más de 1 m/s.
        #expect(velocidad.mediaConcentrica > 0.05 && velocidad.mediaConcentrica < 1.5)
        #expect(velocidad.pico >= velocidad.mediaConcentrica)
        #expect(velocidad.duracionConcentrica > 0.3 && velocidad.duracionConcentrica < 6)
        #expect(velocidad.recorrido > 0.1 && velocidad.recorrido < 1)
        #expect(modelo.resumen.contains("Velocidad media de la subida"))
    }
}

// MARK: - Ángulos

@MainActor
@Suite("Ángulos de cadera y rodilla")
struct AngulosDeLaPiernaTests {

    private func fotograma(_ t: TimeInterval, _ puntos: [NombreArticulacion: CGPoint], confianza: Double = 0.9) -> Fotograma {
        Fotograma(timestamp: t, puntos: puntos, confianzas: puntos.mapValues { _ in confianza })
    }

    @Test("Los ángulos se corrigen con la proporción del video: un ángulo de 45° se mide como 45°")
    func correccionDeProporcion() throws {
        // En píxeles: hombro justo arriba de la cadera y rodilla a 45°. Con un video vertical (aspecto 0,5) las
        // coordenadas normalizadas del eje X salen el doble de grandes.
        let f = fotograma(0, [.hombroIzquierdo: CGPoint(x: 0.5, y: 0.7), .caderaIzquierda: CGPoint(x: 0.5, y: 0.5), .rodillaIzquierda: CGPoint(x: 0.9, y: 0.7)])

        let corregido = MedidorDeAngulos.angulos(f, lado: .izquierdo, aspecto: 0.5)
        let sinCorregir = MedidorDeAngulos.angulos(f, lado: .izquierdo, aspecto: 1)

        #expect(abs(try #require(corregido.cadera) - 45) < 0.01)
        #expect(abs(try #require(sinCorregir.cadera) - 45) > 5)
    }

    @Test("De pie derecho, la cadera y la rodilla miden 180°")
    func dePie() throws {
        let f = fotograma(0, [
            .hombroDerecho: CGPoint(x: 0.5, y: 0.8), .caderaDerecha: CGPoint(x: 0.5, y: 0.5),
            .rodillaDerecha: CGPoint(x: 0.5, y: 0.3), .tobilloDerecho: CGPoint(x: 0.5, y: 0.1)
        ])

        let angulos = MedidorDeAngulos.angulos(f, lado: .derecho, aspecto: 0.5625)

        #expect(abs(try #require(angulos.cadera) - 180) < 0.01)
        #expect(abs(try #require(angulos.rodilla) - 180) < 0.01)
    }

    @Test("Sin alguna articulación (o con poca confianza), ese ángulo no se mide")
    func faltanArticulaciones() {
        let sinTobillo = fotograma(0, [.hombroIzquierdo: CGPoint(x: 0.5, y: 0.8), .caderaIzquierda: CGPoint(x: 0.5, y: 0.5), .rodillaIzquierda: CGPoint(x: 0.6, y: 0.3)])
        let dudoso = fotograma(0, [.hombroIzquierdo: CGPoint(x: 0.5, y: 0.8), .caderaIzquierda: CGPoint(x: 0.5, y: 0.5), .rodillaIzquierda: CGPoint(x: 0.6, y: 0.3)], confianza: 0.1)

        let a = MedidorDeAngulos.angulos(sinTobillo, lado: .izquierdo, aspecto: 1)
        let b = MedidorDeAngulos.angulos(dudoso, lado: .izquierdo, aspecto: 1)

        #expect(a.cadera != nil)
        #expect(a.rodilla == nil)
        #expect(b.cadera == nil)
    }

    @Test("Se elige el lado del cuerpo que Vision ve con más confianza")
    func ladoMasVisible() {
        let izquierdo: [NombreArticulacion: CGPoint] = [.hombroIzquierdo: .zero, .caderaIzquierda: .zero, .rodillaIzquierda: .zero, .tobilloIzquierdo: .zero]
        let derecho: [NombreArticulacion: CGPoint] = [.hombroDerecho: .zero, .caderaDerecha: .zero, .rodillaDerecha: .zero, .tobilloDerecho: .zero]
        let secuencia = [
            Fotograma(timestamp: 0, puntos: izquierdo.merging(derecho) { a, _ in a }, confianzas: Dictionary(uniqueKeysWithValues: izquierdo.keys.map { ($0, 0.4) } + derecho.keys.map { ($0, 0.95) })),
            Fotograma(timestamp: 1, puntos: izquierdo, confianzas: Dictionary(uniqueKeysWithValues: izquierdo.keys.map { ($0, 0.5) }))
        ]

        #expect(MedidorDeAngulos.ladoMasVisible(secuencia) == .derecho)
        #expect(MedidorDeAngulos.ladoMasVisible([]) == .izquierdo)
    }

    @Test("La serie suaviza el temblor y se consulta por instante, con tolerancia")
    func serie() throws {
        // La rodilla se dobla de 180° a 90°, con un cuadro donde Vision se equivoca.
        var fotogramas: [Fotograma] = []
        for i in 0..<30 {
            let t = Double(i) / 30
            let angulo = i < 15 ? 180.0 : 90.0
            let radianes = angulo * .pi / 180
            // Cadera arriba de la rodilla; el tobillo gira alrededor de la rodilla.
            let tobillo = CGPoint(x: 0.5 + 0.2 * sin(.pi - radianes), y: 0.4 + 0.2 * cos(.pi - radianes) * -1)
            fotogramas.append(fotograma(t, [
                .hombroIzquierdo: CGPoint(x: 0.5, y: 0.9), .caderaIzquierda: CGPoint(x: 0.5, y: 0.6),
                .rodillaIzquierda: CGPoint(x: 0.5, y: 0.4), .tobilloIzquierdo: i == 7 ? CGPoint(x: 0.9, y: 0.4) : tobillo
            ]))
        }

        let serie = MedidorDeAngulos.serie(fotogramas, aspecto: 1)

        #expect(serie.lado == .izquierdo)
        let temprano = try #require(serie.angulos(en: 7.0 / 30).rodilla)
        #expect(abs(temprano - 180) < 1)   // el cuadro mal medido no se nota
        #expect(serie.angulos(en: 20).rodilla == nil)   // lejos de todo dato
        #expect(serie.angulos(en: 0).cadera != nil)
    }
}

// MARK: - Marcado del disco

@MainActor
@Suite("Marcado circular del disco")
struct MarcadoCircularTests {

    private let video = CGRect(x: 0, y: 0, width: 360, height: 640)

    @Test("El círculo marcado es un cuadrado en píxeles: su alto es el diámetro del disco")
    func cuadradoEnPixeles() {
        let caja = GeometriaDeMarcado.cajaCircular(centro: CGPoint(x: 180, y: 320), borde: CGPoint(x: 230, y: 320), en: video)

        // Radio de 50 puntos = 100 de diámetro, tanto de ancho como de alto en píxeles.
        #expect(abs(caja.width * video.width - 100) < 0.001)
        #expect(abs(caja.height * video.height - 100) < 0.001)
        #expect(abs(caja.midX - 0.5) < 0.001)
        #expect(abs(caja.midY - 0.5) < 0.001)
    }

    @Test("Las coordenadas del análisis tienen el origen abajo: un disco arriba en la pantalla queda arriba (Y grande)")
    func origenAbajo() {
        let caja = GeometriaDeMarcado.cajaCircular(centro: CGPoint(x: 180, y: 100), borde: CGPoint(x: 180, y: 140), en: video)

        #expect(caja.midY > 0.8)
        // Y vuelve a la pantalla en el mismo lugar.
        let enPantalla = GeometriaDeMarcado.rectangulo(caja, en: video)
        #expect(abs(enPantalla.midY - 100) < 0.001)
        #expect(abs(enPantalla.width - 80) < 0.001)
        #expect(abs(enPantalla.height - 80) < 0.001)
    }

    @Test("Un círculo que se saldría de la imagen se achica hasta que entre")
    func seAchica() {
        let caja = GeometriaDeMarcado.cajaCircular(centro: CGPoint(x: 20, y: 320), borde: CGPoint(x: 220, y: 320), en: video)

        #expect(caja.minX >= -0.0001)
        #expect(abs(caja.width * video.width - 40) < 0.001)   // solo caben 20 puntos de radio
    }

    @Test("Un toque (sin arrastrar) no marca nada: queda demasiado chico")
    func toqueNoMarca() {
        var marcado = MarcadoDeBanca.para(.sentadilla)
        let toque = GeometriaDeMarcado.cajaCircular(centro: CGPoint(x: 180, y: 320), borde: CGPoint(x: 181, y: 320), en: video)

        let seMarco = marcado.marcar(toque)
        #expect(!seMarco)
        #expect(marcado.paso == .discoCercano)
    }

    @Test("Solo el disco cercano se marca como círculo")
    func soloElCercano() {
        #expect(PasoDeMarcado.discoCercano.esCircular)
        #expect(!PasoDeMarcado.discoLejano.esCircular)
        #expect(!PasoDeMarcado.cadera.esCircular)
    }

    @Test("Sentadilla y peso muerto piden solo el disco y se puede omitir; la banca pide los tres y exige el disco")
    func pasosPorLevantamiento() {
        for tipo in [TipoLevantamiento.sentadilla, .pesoMuerto] {
            let marcado = MarcadoDeBanca.para(tipo)
            #expect(marcado.pasos == [.discoCercano])
            #expect(marcado.puedeOmitir)
        }
        let banca = MarcadoDeBanca.para(.pressBanca)
        #expect(banca.pasos == PasoDeMarcado.allCases)
        #expect(!banca.puedeOmitir)   // sin disco cercano no hay análisis de banca
    }

    @Test("Marcar el disco en sentadilla termina el marcado y da las marcas; omitirlo termina sin ellas")
    func marcarYOmitir() throws {
        var conDisco = MarcadoDeBanca.para(.sentadilla)
        let caja = GeometriaDeMarcado.cajaCircular(centro: CGPoint(x: 180, y: 320), borde: CGPoint(x: 230, y: 320), en: video)
        #expect(conDisco.numeroDelPaso == 1)
        let seMarco = conDisco.marcar(caja)
        #expect(seMarco)

        #expect(conDisco.terminado)
        #expect(!conDisco.sinDisco)
        let marcas = try #require(conDisco.marcas(enElSegundo: 1.5))
        #expect(marcas.discoCercano == caja)
        #expect(marcas.discoLejano == nil && marcas.cadera == nil)
        #expect(marcas.tiempo == 1.5)

        var sinDisco = MarcadoDeBanca.para(.pesoMuerto)
        sinDisco.omitir()
        #expect(sinDisco.terminado)
        #expect(sinDisco.sinDisco)
        #expect(sinDisco.marcas(enElSegundo: 1) == nil)

        sinDisco.reiniciar()
        #expect(!sinDisco.terminado)
        #expect(sinDisco.paso == .discoCercano)
    }

    @Test("En la banca no se puede omitir el disco cercano")
    func bancaNoOmiteElDisco() {
        var marcado = MarcadoDeBanca.para(.pressBanca)

        marcado.omitir()

        #expect(marcado.paso == .discoCercano)
    }
}

// MARK: - Cuadros por segundo

@MainActor
@Suite("Cuadros por segundo del video")
struct CuadrosDelVideoTests {

    @Test("60 fps alcanzan; 30 no, y se recomienda usar 60")
    func recomendacion() {
        let bueno = CuadrosDelVideo(porSegundo: 60)
        let casi = CuadrosDelVideo(porSegundo: 59.94)
        let justo = CuadrosDelVideo(porSegundo: 30)

        #expect(bueno.esSuficiente && casi.esSuficiente)
        #expect(!justo.esSuficiente)
        #expect(justo.titulo == "Este video está a 30 fps")
        #expect(casi.titulo == "Este video está a 60 fps")
        #expect(justo.detalle.contains("60 fps"))
        #expect(!bueno.detalle.contains("se recomienda"))
    }
}

// MARK: - Caso de uso completo: guardar la velocidad

@MainActor
@Suite("Velocidad: análisis completo y guardado", .serialized)
struct VelocidadGuardadaTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "VelocidadTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "velocidad@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    private func videoImportado() async throws -> Video {
        let origen = carpeta.appending(path: "origen-\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: origen)
        return try await videoService.importarVideo(desde: origen, de: atleta, pesoKg: 100, moverArchivo: true)
    }

    private let marcaDelDisco = MarcasDeBanca(tiempo: 0, discoCercano: CGRect(x: 0.4, y: 0.3, width: 0.1, height: 0.1))

    private func metricas(de video: Video) -> [String: Double] {
        let guardadas = (video.intento?.metricas as? Set<MetricaAnalisis>) ?? []
        return Dictionary(uniqueKeysWithValues: guardadas.map { ($0.clave, $0.valor) })
    }

    @Test("Banca: la velocidad se mide, se guarda como métrica del intento y aparece en el resultado y en el historial")
    func banca() async throws {
        let video = try await videoImportado()
        let analizador = AnalizarVideoService(context: context, videoService: videoService, seguidor: SeguidorFalso(seguimiento: DatosRealesBanca.pausaClara))
        let marcas = MarcasDeBanca(tiempo: 0, discoCercano: CGRect(x: 0.05, y: 0.44, width: 0.3, height: 0.16))

        let resultado = try await analizador.analizarBanca(video, marcas: marcas)

        let velocidad = try #require(resultado.velocidad)
        let guardadas = metricas(de: video)
        #expect(guardadas.count == 3)
        #expect(guardadas["velocidad_media_concentrica"] == velocidad.mediaConcentrica)
        #expect(guardadas["velocidad_pico"] == velocidad.pico)
        #expect(guardadas["tiempo_concentrico"] == velocidad.duracionConcentrica)
        let unidades = Set(((video.intento?.metricas as? Set<MetricaAnalisis>) ?? []).map(\.unidad))
        #expect(unidades == ["m/s", "s"])

        let intento = try #require(video.intento)
        let pantalla = try #require(ModeloDeResultado(intento: intento))
        #expect(pantalla.velocidad?.mediaConcentrica == velocidad.mediaConcentrica)
        #expect(pantalla.velocidad?.pico == velocidad.pico)
        #expect(pantalla.velocidad?.duracionConcentrica == velocidad.duracionConcentrica)

        let fila = FilaDelHistorial(video)
        #expect(fila.velocidadMedia == velocidad.mediaConcentrica)
        let texto = try #require(fila.medidasTexto)
        #expect(texto.hasPrefix("100 kg · "))
        #expect(texto.hasSuffix(" m/s"))
    }

    @Test("Sentadilla con el disco marcado: se sigue, se mide la subida y se guarda todo")
    func sentadillaConDisco() async throws {
        let video = try await videoImportado()
        let extractor = ExtractorFalso(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida))
        // Primero sin disco, para conocer el tramo que encuentra el análisis.
        let sinDisco = AnalizarVideoService(context: context, videoService: videoService, extractor: extractor)
        let tramo = try await sinDisco.analizar(video, tipo: .sentadilla).segmento
        #expect(video.intento?.metricas?.count ?? 0 == 0)
        #expect(!sinDisco.almacenDeDisco.existe(para: video.id))

        // El disco baja al fondo y sube con velocidad constante: 0,30 de alto = 1,35 m (disco de 0,1 de alto = 0,45 m).
        let bajada = tramo.tiempoDelExtremo - tramo.inicio
        let subida = tramo.fin - tramo.tiempoDelExtremo
        let seguimiento = SeguimientoDeBanca(
            diametroDelDisco: 0.1,
            discoCercano: trayectoria([Tramo(duracion: bajada, desde: 0.60, hasta: 0.30), Tramo(duracion: subida, desde: 0.30, hasta: 0.60), .quieto(0.5, en: 0.60)], desde: tramo.inicio)
        )
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: extractor, seguidor: SeguidorFalso(seguimiento: seguimiento))

        let resultado = try await analizador.analizar(video, tipo: .sentadilla, disco: marcaDelDisco)

        let velocidad = try #require(resultado.velocidad)
        let esperada = 0.30 * metrosPorUnidad / subida
        #expect(abs(velocidad.mediaConcentrica - esperada) / esperada < 0.08)
        #expect(analizador.almacenDeDisco.existe(para: video.id))
        #expect(analizador.almacenDePoses.existe(para: video.id))
        #expect(!analizador.almacenDeBanca.existe(para: video.id))
        #expect(metricas(de: video)["velocidad_media_concentrica"] == velocidad.mediaConcentrica)
        let guardado = try #require(analizador.almacenDeDisco.cargar(para: video.id))
        #expect(guardado.seguimiento == seguimiento)

        // El visor muestra la misma velocidad que se guardó.
        let modelo = ModeloDeAnalisisVisual(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida), tipo: .sentadilla, seguimientoDelDisco: guardado.seguimiento)
        #expect(modelo.disco?.velocidad == velocidad)
        #expect(modelo.resumen.contains("Velocidad media de la subida"))
        #expect(!modelo.angulos(aspecto: 0.5625).angulos(en: tramo.tiempoDelExtremo).isVacio)
    }

    @Test("Volver a analizar sin disco borra la velocidad y el recorrido anteriores")
    func sinDiscoBorraLoAnterior() async throws {
        let video = try await videoImportado()
        let extractor = ExtractorFalso(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida))
        let tramo = try await AnalizarVideoService(context: context, videoService: videoService, extractor: extractor).analizar(video, tipo: .sentadilla).segmento
        let seguimiento = SeguimientoDeBanca(
            diametroDelDisco: 0.1,
            discoCercano: trayectoria([Tramo(duracion: tramo.tiempoDelExtremo - tramo.inicio, desde: 0.60, hasta: 0.30), Tramo(duracion: tramo.fin - tramo.tiempoDelExtremo, desde: 0.30, hasta: 0.60), .quieto(0.5, en: 0.60)], desde: tramo.inicio)
        )
        let conDisco = AnalizarVideoService(context: context, videoService: videoService, extractor: extractor, seguidor: SeguidorFalso(seguimiento: seguimiento))
        try await conDisco.analizar(video, tipo: .sentadilla, disco: marcaDelDisco)
        #expect(metricas(de: video).count == 3)

        let resultado = try await conDisco.analizar(video, tipo: .sentadilla)

        #expect(resultado.velocidad == nil)
        #expect(metricas(de: video).isEmpty)
        #expect(!conDisco.almacenDeDisco.existe(para: video.id))
        #expect(FilaDelHistorial(video).velocidadMedia == nil)
    }

    @Test("Si Vision pierde el disco, el análisis sale igual, sin velocidad")
    func seguimientoQueFalla() async throws {
        let video = try await videoImportado()
        let extractor = ExtractorFalso(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida))
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: extractor, seguidor: SeguidorQueFalla())

        let resultado = try await analizador.analizar(video, tipo: .sentadilla, disco: marcaDelDisco)

        #expect(resultado.velocidad == nil)
        #expect(video.intento != nil)
        #expect(metricas(de: video).isEmpty)
        #expect(!analizador.almacenDeDisco.existe(para: video.id))
    }

    @Test("Eliminar el video borra también el recorrido del disco")
    func eliminar() async throws {
        let video = try await videoImportado()
        let extractor = ExtractorFalso(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida))
        let tramo = try await AnalizarVideoService(context: context, videoService: videoService, extractor: extractor).analizar(video, tipo: .sentadilla).segmento
        let seguimiento = SeguimientoDeBanca(
            diametroDelDisco: 0.1,
            discoCercano: trayectoria([Tramo(duracion: tramo.tiempoDelExtremo - tramo.inicio, desde: 0.60, hasta: 0.30), Tramo(duracion: tramo.fin - tramo.tiempoDelExtremo, desde: 0.30, hasta: 0.60), .quieto(0.5, en: 0.60)], desde: tramo.inicio)
        )
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: extractor, seguidor: SeguidorFalso(seguimiento: seguimiento))
        try await analizador.analizar(video, tipo: .sentadilla, disco: marcaDelDisco)
        let id = video.id
        #expect(analizador.almacenDeDisco.existe(para: id))

        try videoService.eliminarVideo(video)

        #expect(!analizador.almacenDeDisco.existe(para: id))
    }

    @Test("Los intentos sin velocidad guardada (anteriores a esta versión) no la muestran")
    func intentoViejo() async throws {
        let video = try await videoImportado()
        let extractor = ExtractorFalso(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida))
        try await AnalizarVideoService(context: context, videoService: videoService, extractor: extractor).analizar(video, tipo: .sentadilla)

        let intento = try #require(video.intento)
        let pantalla = try #require(ModeloDeResultado(intento: intento))

        #expect(pantalla.velocidad == nil)
        #expect(FilaDelHistorial(video).medidasTexto == "100 kg")
    }
}

/// Un seguidor que no puede seguir nada (como Vision en el simulador).
nonisolated struct SeguidorQueFalla: SeguidorDeBanca {
    func seguir(en url: URL, marcas: MarcasDeBanca, hasta: TimeInterval?, fpsMaximo: Double) async throws -> SeguimientoDeBanca {
        throw ErrorDeSeguimiento.visionNoDisponible("simulado")
    }
}

private extension AngulosDeLaPierna {
    var isVacio: Bool { cadera == nil && rodilla == nil }
}
