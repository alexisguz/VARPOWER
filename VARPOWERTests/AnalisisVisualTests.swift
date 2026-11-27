import CoreData
import CoreGraphics
import Foundation
import Testing
import Vision
@testable import VARPOWER

// MARK: - Guardar y recuperar las posiciones

@Suite("Almacén de poses")
struct AlmacenDePosesTests {

    private func carpetaNueva() throws -> URL {
        let carpeta = FileManager.default.temporaryDirectory.appending(path: "AlmacenTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        return carpeta
    }

    @Test("Lo guardado se recupera igual (ida y vuelta con datos reales)")
    func idaYVuelta() throws {
        let carpeta = try carpetaNueva()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenDePoses(directorio: carpeta)
        let id = UUID()
        let original = DatosReales.extraccion(DatosReales.sentadillaConRebote)

        try almacen.guardar(original, para: id)
        let recuperada = try #require(almacen.cargar(para: id))

        #expect(recuperada.cuadrosAnalizados == original.cuadrosAnalizados)
        #expect(recuperada.muestras.count == original.muestras.count)
        for (a, b) in zip(original.muestras, recuperada.muestras) {
            #expect(a.timestamp == b.timestamp)
            #expect(a.articulaciones == b.articulaciones)
        }
    }

    @Test("Se guarda el rango que se analizó")
    func guardaElRango() throws {
        let carpeta = try carpetaNueva()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenDePoses(directorio: carpeta)
        let id = UUID()
        try almacen.guardar(DatosReales.extraccion(DatosReales.sentadillaValida), rango: 1.5...4.0, para: id)

        let datos = try Data(contentsOf: almacen.url(para: id))
        let guardadas = try JSONDecoder().decode(PosesGuardadas.self, from: datos)

        #expect(guardadas.rangoAnalizado == [1.5, 4.0])
        #expect(guardadas.version == 1)
    }

    @Test("El archivo usa los nombres del dominio y no los de Vision")
    func formatoLegible() throws {
        let carpeta = try carpetaNueva()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenDePoses(directorio: carpeta)
        let id = UUID()
        try almacen.guardar(DatosReales.extraccion(DatosReales.sentadillaValida), para: id)

        let texto = try String(contentsOf: almacen.url(para: id), encoding: .utf8)

        #expect(texto.contains("caderaIzquierda"))
        #expect(!texto.contains("left_upLeg_joint"))
    }

    @Test("Sin archivo, o con un archivo dañado, no hay análisis guardado")
    func sinArchivoODañado() throws {
        let carpeta = try carpetaNueva()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenDePoses(directorio: carpeta)
        let id = UUID()

        #expect(almacen.cargar(para: id) == nil)
        #expect(!almacen.existe(para: id))

        try Data("esto no es json".utf8).write(to: almacen.url(para: id))
        #expect(almacen.existe(para: id))
        #expect(almacen.cargar(para: id) == nil)
    }

    @Test("Una versión de formato desconocida se ignora en vez de leerse mal")
    func versionDesconocida() throws {
        let carpeta = try carpetaNueva()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenDePoses(directorio: carpeta)
        let id = UUID()
        let futuro = PosesGuardadas(version: 99, cuadrosAnalizados: 1, rangoAnalizado: nil, muestras: [])
        try JSONEncoder().encode(futuro).write(to: almacen.url(para: id))

        #expect(almacen.cargar(para: id) == nil)
    }

    @Test("Eliminar borra el archivo")
    func eliminar() throws {
        let carpeta = try carpetaNueva()
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let almacen = AlmacenDePoses(directorio: carpeta)
        let id = UUID()
        try almacen.guardar(DatosReales.extraccion(DatosReales.sentadillaValida), para: id)

        almacen.eliminar(para: id)

        #expect(!almacen.existe(para: id))
    }
}

// MARK: - Geometría del esqueleto

@Suite("Esqueleto")
struct EsqueletoTests {

    private func punto(_ x: Double, _ y: Double, _ confianza: Float = 0.9) -> PuntoDetectado {
        PuntoDetectado(ubicacion: CGPoint(x: x, y: y), confianza: confianza)
    }

    @Test("Un hueso se dibuja solo si sus dos extremos se detectaron")
    func huesosCompletos() {
        let muestra = MuestraDePose(timestamp: 0, articulaciones: [
            .leftHip: punto(0.4, 0.5), .leftKnee: punto(0.4, 0.3),          // hueso completo
            .leftElbow: punto(0.3, 0.7)                                      // el codo está, pero falta el hombro y la muñeca
        ])

        let huesos = Esqueleto.huesos(de: muestra)

        #expect(huesos.count == 1)
        #expect(huesos.first?.desde == CGPoint(x: 0.4, y: 0.5))
        #expect(huesos.first?.hasta == CGPoint(x: 0.4, y: 0.3))
    }

    @Test("La confianza de un hueso es la de su extremo más débil")
    func confianzaDelHueso() {
        let muestra = MuestraDePose(timestamp: 0, articulaciones: [
            .leftHip: punto(0.4, 0.5, 0.9), .leftKnee: punto(0.4, 0.3, 0.35)
        ])

        #expect(Esqueleto.huesos(de: muestra).first?.confianza == 0.35)
    }

    @Test("Las articulaciones con confianza menor al mínimo no se dibujan")
    func confianzaMinima() {
        let muestra = MuestraDePose(timestamp: 0, articulaciones: [
            .leftHip: punto(0.4, 0.5, 0.9), .leftKnee: punto(0.4, 0.3, 0.05)
        ])

        #expect(Esqueleto.huesos(de: muestra, confianzaMinima: 0.1).isEmpty)
        #expect(Esqueleto.puntos(de: muestra, confianzaMinima: 0.1).count == 1)
        #expect(Esqueleto.puntos(de: muestra, confianzaMinima: 0.0).count == 2)
    }

    @Test("Un punto normalizado de Vision se pasa a pantalla invirtiendo el eje Y")
    func conversionAPantalla() {
        let rect = CGRect(x: 10, y: 100, width: 200, height: 400)

        // Vision: (0, 0) es abajo a la izquierda y (1, 1) arriba a la derecha.
        #expect(Esqueleto.punto(CGPoint(x: 0, y: 0), en: rect) == CGPoint(x: 10, y: 500))
        #expect(Esqueleto.punto(CGPoint(x: 1, y: 1), en: rect) == CGPoint(x: 210, y: 100))
        #expect(Esqueleto.punto(CGPoint(x: 0.5, y: 0.5), en: rect) == CGPoint(x: 110, y: 300))
    }

    @Test("El rectángulo del video mantiene la proporción y queda centrado")
    func rectaDelVideo() {
        let contenedor = CGRect(x: 0, y: 0, width: 400, height: 400)

        // Video vertical (9:16) en un contenedor cuadrado: ocupa todo el alto, con barras a los lados.
        let vertical = Esqueleto.rectaDelVideo(tamaño: CGSize(width: 1080, height: 1920), en: contenedor)
        #expect(vertical.height == 400)
        #expect(abs(vertical.width - 225) < 0.01)
        #expect(abs(vertical.midX - 200) < 0.01)

        // Video horizontal (16:9): ocupa todo el ancho, con barras arriba y abajo.
        let horizontal = Esqueleto.rectaDelVideo(tamaño: CGSize(width: 1920, height: 1080), en: contenedor)
        #expect(horizontal.width == 400)
        #expect(abs(horizontal.height - 225) < 0.01)
        #expect(abs(horizontal.midY - 200) < 0.01)
    }

    @Test("Con un tamaño inválido el rectángulo es el del contenedor")
    func rectaInvalida() {
        let contenedor = CGRect(x: 5, y: 5, width: 100, height: 100)

        #expect(Esqueleto.rectaDelVideo(tamaño: .zero, en: contenedor) == contenedor)
    }

    @Test("Con las posiciones reales se dibujan los huesos del tronco y las piernas")
    func conDatosReales() throws {
        let extraccion = DatosReales.extraccion(DatosReales.sentadillaValida)
        let muestra = try #require(extraccion.muestras.first)

        let huesos = Esqueleto.huesos(de: muestra)

        // Hay hombros, caderas, rodillas: hombros (1) + cadera (1) + torso (2) + muslos (2) = 6 huesos.
        #expect(huesos.count == 6)
        #expect(huesos.allSatisfy { (0...1).contains($0.desde.x) && (0...1).contains($0.desde.y) })
    }
}

// MARK: - Modelo de la pantalla

@Suite("Modelo de análisis visual")
struct ModeloDeAnalisisVisualTests {

    private let valida = ModeloDeAnalisisVisual(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida), tipo: .sentadilla, duracionDelVideo: 5.83)
    private let conRebote = ModeloDeAnalisisVisual(extraccion: DatosReales.extraccion(DatosReales.sentadillaConRebote), tipo: .sentadilla, duracionDelVideo: 4.77)

    // MARK: Sentadilla válida

    @Test("La sentadilla válida se segmenta y no tiene violaciones")
    func validaSegmento() throws {
        let tramo = try #require(valida.tramo)

        #expect(tramo.inicio > 0.2 && tramo.inicio < 0.8)
        #expect(tramo.fin > 3.0 && tramo.fin < 3.7)
        #expect(valida.validacion?.esValido == true)
        #expect(valida.resumen.contains("válido"))
        #expect(valida.resumen.contains("Tramo analizado"))
    }

    @Test("La sentadilla válida solo marca el fondo")
    func validaMarcas() {
        #expect(valida.marcas.map(\.titulo) == ["Fondo"])
        #expect(abs((valida.marcas.first?.tiempo ?? 0) - 1.74) < 0.3)
    }

    // MARK: Sentadilla con rebote

    @Test("La sentadilla con rebote marca el fondo y el momento del rebote")
    func reboteMarcas() throws {
        #expect(conRebote.validacion?.violaciones.contains(.reboteEnFondo) == true)
        #expect(conRebote.marcas.map(\.titulo) == ["Fondo", "Rebote"])
        let rebote = try #require(conRebote.marcas.first { $0.titulo == "Rebote" })
        #expect(rebote.tipo == .violacion)
        #expect(abs(rebote.tiempo - 2.29) < 0.4)
        #expect(conRebote.resumen.contains("inválido"))
    }

    // MARK: Curva y escala del gráfico

    @Test("La curva sigue la cadera y el rango de alturas la contiene con margen")
    func curva() {
        #expect(!valida.curva.isEmpty)
        let alturas = valida.curva.map(\.altura)
        #expect(valida.rangoDeAltura.lowerBound < alturas.min()!)
        #expect(valida.rangoDeAltura.upperBound > alturas.max()!)
        #expect(valida.nombreDeLaCurva == "Altura de la cadera")
    }

    @Test("La duración del gráfico es la del video, o la de las muestras si es mayor")
    func duracion() {
        #expect(valida.duracion == 5.83)
        let corto = ModeloDeAnalisisVisual(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida), tipo: .sentadilla, duracionDelVideo: 1)
        #expect(corto.duracion > 5)   // las muestras llegan hasta ~5.8 s
    }

    // MARK: Buscar el cuadro

    @Test("Se encuentra la muestra más cercana a cada instante")
    func muestraMasCercana() throws {
        let m = try #require(valida.muestra(cercaDe: 2.0))

        #expect(abs(m.timestamp - 2.0) < 0.05)
        #expect(valida.muestra(cercaDe: 0.0)?.timestamp == valida.muestras.first?.timestamp)
        #expect(valida.muestra(cercaDe: 5.8)?.timestamp == valida.muestras.last?.timestamp)
    }

    @Test("Si el atleta no fue detectado cerca de ese instante, no hay esqueleto")
    func sinMuestraCerca() {
        // Muestras en 0.0, 0.1 y 5.0 s: a los 2.5 s no hay ninguna a menos de 0.2 s.
        func p(_ t: TimeInterval) -> MuestraDePose {
            MuestraDePose(timestamp: t, articulaciones: [.leftHip: PuntoDetectado(ubicacion: CGPoint(x: 0.5, y: 0.5), confianza: 0.9)])
        }
        let modelo = ModeloDeAnalisisVisual(extraccion: ExtraccionDePoses(muestras: [p(0), p(0.1), p(5)], cuadrosAnalizados: 3), tipo: .sentadilla)

        #expect(modelo.muestra(cercaDe: 2.5) == nil)
        #expect(modelo.muestra(cercaDe: 0.05) != nil)
        #expect(modelo.muestra(cercaDe: 4.9) != nil)
        #expect(modelo.muestra(cercaDe: -1) == nil)
    }

    @Test("Sin muestras no hay nada que mostrar")
    func sinMuestras() {
        let vacio = ModeloDeAnalisisVisual(extraccion: ExtraccionDePoses(muestras: [], cuadrosAnalizados: 0), tipo: .sentadilla)

        #expect(vacio.muestra(cercaDe: 1) == nil)
        #expect(vacio.tramo == nil)
        #expect(vacio.marcas.isEmpty)
        #expect(vacio.rangoDeAltura == 0...1)
    }

    // MARK: Tramo

    @Test("Un instante está en el tramo si cae entre su inicio y su fin")
    func enElTramo() throws {
        let tramo = try #require(valida.tramo)

        #expect(valida.estaEnElTramo((tramo.inicio + tramo.fin) / 2))
        #expect(!valida.estaEnElTramo(tramo.inicio - 0.5))
        #expect(!valida.estaEnElTramo(tramo.fin + 0.5))
    }

    @Test("Si no se encuentra el intento, el resumen explica por qué")
    func sinIntento() {
        // Se mira una sentadilla como si fuera peso muerto: la cadera baja y sube, pero el motor busca un pico.
        // Con una persona quieta no hay recorrido.
        func quieta(_ t: TimeInterval) -> MuestraDePose {
            let p = PuntoDetectado(ubicacion: CGPoint(x: 0.5, y: 0.5), confianza: 0.9)
            let h = PuntoDetectado(ubicacion: CGPoint(x: 0.5, y: 0.8), confianza: 0.9)
            return MuestraDePose(timestamp: t, articulaciones: [.leftHip: p, .rightHip: p, .leftShoulder: h, .rightShoulder: h])
        }
        let muestras = (0..<60).map { quieta(Double($0) / 30) }

        let modelo = ModeloDeAnalisisVisual(extraccion: ExtraccionDePoses(muestras: muestras, cuadrosAnalizados: 60), tipo: .sentadilla)

        #expect(modelo.tramo == nil)
        #expect(modelo.validacion == nil)
        #expect(modelo.resumen.contains("No se detectó un levantamiento de sentadilla"))
        #expect(!modelo.estaEnElTramo(1))
    }

    @Test("Cambiar el levantamiento recalcula todo")
    func cambiarDeLevantamiento() {
        // Las mismas posiciones, analizadas como press de banca: la curva pasa a seguir la barra (muñecas),
        // que en estos datos no existen, así que no se puede segmentar.
        let comoBanca = ModeloDeAnalisisVisual(extraccion: DatosReales.extraccion(DatosReales.sentadillaValida), tipo: .pressBanca)

        #expect(comoBanca.nombreDeLaCurva == "Altura de la barra")
        #expect(comoBanca.curva.isEmpty)
        #expect(comoBanca.tramo == nil)
    }
}

// MARK: - Integración con el análisis

@MainActor
@Suite("Posiciones guardadas por el análisis", .serialized)
struct PosesGuardadasPorElAnalisisTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "PosesAnalisisTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "poses@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    private func videoImportado() async throws -> Video {
        let origen = carpeta.appending(path: "origen-\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: origen)
        return try await videoService.importarVideo(desde: origen, de: atleta, moverArchivo: true)
    }

    private func analizador(_ extraccion: ExtraccionDePoses) -> AnalizarVideoService {
        AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion))
    }

    @Test("Al analizar un video se guardan sus posiciones")
    func seGuardan() async throws {
        let video = try await videoImportado()
        let extraccion = DatosReales.extraccion(DatosReales.sentadillaValida)

        try await analizador(extraccion).analizar(video, tipo: .sentadilla)

        let almacen = AlmacenDePoses(directorio: videoService.directorio)
        let guardadas = try #require(almacen.cargar(para: video.id))
        #expect(guardadas.muestras.count == extraccion.muestras.count)
    }

    @Test("Las posiciones se guardan aunque el análisis se rechace, para poder ver por qué")
    func seGuardanAunqueSeRechace() async throws {
        let video = try await videoImportado()
        // Una persona quieta: el análisis falla con "movimiento no detectado".
        let quieta = (0..<60).map { i -> MuestraDePose in
            let p = PuntoDetectado(ubicacion: CGPoint(x: 0.5, y: 0.5), confianza: 0.9)
            let h = PuntoDetectado(ubicacion: CGPoint(x: 0.5, y: 0.8), confianza: 0.9)
            return MuestraDePose(timestamp: Double(i) / 30, articulaciones: [.leftHip: p, .rightHip: p, .leftShoulder: h, .rightShoulder: h])
        }

        await #expect(throws: ErrorDeAnalisis.movimientoNoDetectado(.sentadilla)) {
            try await analizador(ExtraccionDePoses(muestras: quieta, cuadrosAnalizados: 60)).analizar(video, tipo: .sentadilla)
        }

        #expect(AlmacenDePoses(directorio: videoService.directorio).existe(para: video.id))
        #expect(video.intento == nil)
    }

    @Test("Eliminar el video borra también sus posiciones guardadas")
    func seBorranConElVideo() async throws {
        let video = try await videoImportado()
        try await analizador(DatosReales.extraccion(DatosReales.sentadillaValida)).analizar(video, tipo: .sentadilla)
        let id = video.id
        let almacen = AlmacenDePoses(directorio: videoService.directorio)
        #expect(almacen.existe(para: id))

        try videoService.eliminarVideo(video)

        #expect(!almacen.existe(para: id))
        let restos = (try? FileManager.default.contentsOfDirectory(atPath: videoService.directorio.path)) ?? []
        #expect(restos.isEmpty, "Quedaron archivos: \(restos)")
    }

    @Test("Volver a analizar reemplaza las posiciones guardadas")
    func seReemplazan() async throws {
        let video = try await videoImportado()
        let almacen = AlmacenDePoses(directorio: videoService.directorio)

        try await analizador(DatosReales.extraccion(DatosReales.sentadillaValida)).analizar(video, tipo: .sentadilla)
        let primera = try #require(almacen.cargar(para: video.id)).muestras.count
        try await analizador(DatosReales.extraccion(DatosReales.sentadillaConRebote)).analizar(video, tipo: .sentadilla)
        let segunda = try #require(almacen.cargar(para: video.id)).muestras.count

        #expect(primera != segunda)
        #expect(segunda == DatosReales.sentadillaConRebote.count)
    }
}

// MARK: - Geometría del gráfico

@Suite("Geometría del gráfico")
struct GeometriaDelGraficoTests {

    private let geometria = GeometriaDelGrafico(duracion: 5, rangoDeAltura: 1...3, tamaño: CGSize(width: 300, height: 100))

    @Test("El tiempo se reparte a lo ancho: 0 s a la izquierda y la duración a la derecha")
    func tiempoAX() {
        #expect(geometria.x(paraTiempo: 0) == 0)
        #expect(geometria.x(paraTiempo: 2.5) == 150)
        #expect(geometria.x(paraTiempo: 5) == 300)
    }

    @Test("De posición a tiempo y de vuelta da lo mismo")
    func idaYVuelta() {
        for tiempo in [0.0, 0.7, 2.5, 4.99, 5.0] {
            #expect(abs(geometria.tiempo(paraX: geometria.x(paraTiempo: tiempo)) - tiempo) < 1e-9)
        }
    }

    @Test("Si el dedo se sale del gráfico, el tiempo queda dentro del video")
    func fueraDeLosBordes() {
        #expect(geometria.tiempo(paraX: -50) == 0)
        #expect(geometria.tiempo(paraX: 900) == 5)
        #expect(geometria.x(paraTiempo: -3) == 0)
        #expect(geometria.x(paraTiempo: 99) == 300)
    }

    @Test("La altura más alta queda arriba del gráfico y la más baja abajo, con margen")
    func alturaAY() {
        let arriba = geometria.y(paraAltura: 3)
        let abajo = geometria.y(paraAltura: 1)
        let medio = geometria.y(paraAltura: 2)

        #expect(arriba == 14)            // el margen superior
        #expect(abajo == 86)             // 100 - margen
        #expect(abs(medio - 50) < 0.001)
        #expect(arriba < medio && medio < abajo)
    }

    @Test("Una altura fuera del rango se recorta a los bordes")
    func alturaFueraDeRango() {
        #expect(geometria.y(paraAltura: 10) == geometria.y(paraAltura: 3))
        #expect(geometria.y(paraAltura: -10) == geometria.y(paraAltura: 1))
    }

    @Test("Sin duración, rango o tamaño no hay división por cero")
    func casosDegenerados() {
        let sinDuracion = GeometriaDelGrafico(duracion: 0, rangoDeAltura: 1...3, tamaño: CGSize(width: 300, height: 100))
        #expect(sinDuracion.x(paraTiempo: 1) == 0)

        let rangoPlano = GeometriaDelGrafico(duracion: 5, rangoDeAltura: 2...2, tamaño: CGSize(width: 300, height: 100))
        #expect(rangoPlano.y(paraAltura: 2) == 50)

        let sinAncho = GeometriaDelGrafico(duracion: 5, rangoDeAltura: 1...3, tamaño: .zero)
        #expect(sinAncho.tiempo(paraX: 10) == 0)
    }

    @Test("Un punto de la curva se ubica por su tiempo y su altura")
    func puntoDeLaCurva() {
        let punto = geometria.punto(MuestraDeAltura(timestamp: 2.5, altura: 2))

        #expect(punto.x == 150)
        #expect(abs(punto.y - 50) < 0.001)
    }
}
