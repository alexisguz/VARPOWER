import CoreData
import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

@Suite("Recorte manual: selección del tramo")
struct SeleccionDeRecorteTests {

    @Test("Empieza con el video entero y así no pide ningún rango")
    func videoEntero() {
        let seleccion = SeleccionDeRecorte(duracion: 20)

        #expect(seleccion.inicio == 0)
        #expect(seleccion.fin == 20)
        #expect(seleccion.esElVideoEntero)
        #expect(seleccion.rango == nil)
    }

    @Test("Mover una manija recorta de ese lado")
    func recorta() {
        var seleccion = SeleccionDeRecorte(duracion: 20)

        seleccion.mover(.inicio, a: 4)
        seleccion.mover(.fin, a: 12.5)

        #expect(seleccion.rango == 4...12.5)
        #expect(seleccion.duracionElegida == 8.5)
    }

    @Test("Las manijas no se salen del video ni dejan un tramo más corto que el mínimo")
    func limites() {
        var seleccion = SeleccionDeRecorte(duracion: 20)

        seleccion.mover(.inicio, a: -3)
        seleccion.mover(.fin, a: 99)
        #expect(seleccion.esElVideoEntero)

        seleccion.mover(.inicio, a: 25)
        #expect(seleccion.inicio == 20 - SeleccionDeRecorte.duracionMinima)

        seleccion.usarElVideoEntero()
        seleccion.mover(.fin, a: 0)
        #expect(seleccion.fin == SeleccionDeRecorte.duracionMinima)
    }

    @Test("En un video más corto que el mínimo las manijas quedan en los bordes")
    func videoCorto() {
        var seleccion = SeleccionDeRecorte(duracion: 1.5)

        seleccion.mover(.inicio, a: 1)
        seleccion.mover(.fin, a: 0.5)

        #expect(seleccion.inicio == 0)
        #expect(seleccion.fin == 1.5)
        #expect(seleccion.rango == nil)
    }

    @Test("Retoma el recorte anterior, y lo ajusta o descarta si no entra en el video")
    func recorteAnterior() {
        #expect(SeleccionDeRecorte(duracion: 20, rango: 3...9).rango == 3...9)
        #expect(SeleccionDeRecorte(duracion: 8, rango: 3...9).rango == 3...8)
        #expect(SeleccionDeRecorte(duracion: 4, rango: 3...9).rango == nil)
    }

    @Test("El dedo agarra la manija más cercana, aunque estén casi juntas")
    func manijaCercana() {
        let seleccion = SeleccionDeRecorte(duracion: 60, rango: 20...22)

        #expect(seleccion.manijaCercana(a: 5) == .inicio)
        #expect(seleccion.manijaCercana(a: 20.9) == .inicio)
        #expect(seleccion.manijaCercana(a: 21.1) == .fin)
        #expect(seleccion.manijaCercana(a: 50) == .fin)
    }

    @Test("Convierte entre posiciones de la barra y segundos")
    func geometria() {
        let seleccion = SeleccionDeRecorte(duracion: 20)

        #expect(seleccion.posicion(de: 5, ancho: 200) == 50)
        #expect(seleccion.posicion(de: 30, ancho: 200) == 200)
        #expect(seleccion.tiempo(enLaPosicion: 50, ancho: 200) == 5)
        #expect(seleccion.tiempo(enLaPosicion: -10, ancho: 200) == 0)
        #expect(seleccion.tiempo(enLaPosicion: 50, ancho: 0) == 0)
    }

    @Test("Muestra los tiempos con minutos y décimas")
    func formato() {
        #expect(SeleccionDeRecorte.formatear(3.44) == "0:03.4")
        #expect(SeleccionDeRecorte.formatear(59.96) == "1:00.0")
        #expect(SeleccionDeRecorte.formatear(75.2) == "1:15.2")
    }
}

@Suite("Recorte manual: se recuerda por video", .serialized)
struct AlmacenDeRecorteTests {

    let almacen = AlmacenDeRecorte(directorio: FileManager.default.temporaryDirectory.appending(path: "RecorteTests-\(UUID().uuidString)"))

    @Test("Guarda el tramo de cada video por separado")
    func guardaYCarga() throws {
        let uno = UUID()
        let otro = UUID()

        try almacen.guardar(2.5...9, para: uno)

        #expect(almacen.cargar(para: uno) == 2.5...9)
        #expect(almacen.cargar(para: otro) == nil)
    }

    @Test("Elegir todo el video borra el recorte guardado")
    func videoEnteroBorra() throws {
        let id = UUID()
        try almacen.guardar(2.5...9, para: id)

        try almacen.guardar(nil, para: id)
        try almacen.guardar(nil, para: id)   // sin archivo tampoco falla

        #expect(almacen.cargar(para: id) == nil)
        #expect(!FileManager.default.fileExists(atPath: almacen.url(para: id).path))
    }

    @Test("Un archivo dañado o con un tramo imposible se ignora")
    func archivoDanado() throws {
        let id = UUID()
        try FileManager.default.createDirectory(at: almacen.directorio, withIntermediateDirectories: true)

        try Data("basura".utf8).write(to: almacen.url(para: id))
        #expect(almacen.cargar(para: id) == nil)

        try Data(#"{"inicio": 9, "fin": 2}"#.utf8).write(to: almacen.url(para: id))
        #expect(almacen.cargar(para: id) == nil)
    }
}

@MainActor
@Suite("Recorte manual en el análisis de banca", .serialized)
struct RecorteDeBancaTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "RecorteBancaTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "recorte@test.com"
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

    private var marcas: MarcasDeBanca {
        MarcasDeBanca(tiempo: 0, discoCercano: CGRect(x: 0.05, y: 0.44, width: 0.3, height: 0.16), discoLejano: nil, cadera: nil)
    }

    private func servicio() -> AnalizarVideoService {
        AnalizarVideoService(context: context, videoService: videoService, seguidor: SeguidorFalso(seguimiento: DatosRealesBanca.pausaClara))
    }

    @Test("El seguimiento termina donde termina el recorte")
    func seSigueHastaElFinalDelRecorte() async throws {
        let video = try await videoImportado()
        let analizador = servicio()
        let completo = try await analizador.analizarBanca(video, marcas: marcas)
        let corte = completo.segmento.fin + 0.5

        let recortado = try await analizador.analizarBanca(video, marcas: marcas, rango: 0...corte)

        #expect(recortado.segmento.fin <= corte)
        #expect(recortado.rango == 0...corte)
        #expect(analizador.almacenDeBanca.cargar(para: video.id)?.rango == 0...corte)
        #expect(recortado.validacion.veredicto == completo.validacion.veredicto)
        let guardada = try #require(analizador.almacenDeBanca.cargar(para: video.id))
        #expect(guardada.seguimiento.discoCercano.allSatisfy { $0.tiempo <= corte })
    }

    @Test("Si el recorte corta antes de terminar de subir, se rechaza y no se guarda el intento")
    func recorteQueCortaLaSubida() async throws {
        let video = try await videoImportado()
        guard case .success(let completo) = evaluarBanca(DatosRealesBanca.pausaClara) else {
            Issue.record("Los datos de prueba tienen que poder analizarse")
            return
        }
        // A mitad de la subida: la barra recuperó solo la mitad del recorrido.
        let subida = curvaDeLaBarra(DatosRealesBanca.pausaClara).filter { $0.timestamp > completo.segmento.tiempoDelExtremo }
        let fondo = try #require(subida.map(\.altura).min())
        let corte = try #require(subida.first { $0.altura >= fondo + 0.5 * completo.segmento.recorrido }).timestamp

        await #expect(throws: ErrorDeAnalisis.ascensoIncompleto) {
            try await servicio().analizarBanca(video, marcas: marcas, rango: 0...corte)
        }

        #expect(video.intento == nil)
    }

    @Test("Si el recorte corta en el pecho, no hay levantamiento que analizar y no se guarda nada")
    func recorteQueCortaEnElPecho() async throws {
        let video = try await videoImportado()
        guard case .success(let completo) = evaluarBanca(DatosRealesBanca.pausaClara) else {
            Issue.record("Los datos de prueba tienen que poder analizarse")
            return
        }
        let corte = completo.segmento.tiempoDelExtremo + 0.1

        await #expect(throws: ErrorDeAnalisis.movimientoNoDetectado(.pressBanca)) {
            try await servicio().analizarBanca(video, marcas: marcas, rango: 0...corte)
        }

        #expect(video.intento == nil)
    }

    @Test("Eliminar el video borra también su recorte")
    func eliminarVideoBorraElRecorte() async throws {
        let video = try await videoImportado()
        let almacen = AlmacenDeRecorte(directorio: videoService.directorio)
        let id = video.id
        try almacen.guardar(1...4, para: id)

        try videoService.eliminarVideo(video)

        #expect(almacen.cargar(para: id) == nil)
    }
}

@Suite("Recorte manual: el visor muestra solo el fragmento")
struct FragmentoEnElVisorTests {

    @Test("Sin recorte, el fragmento es el video entero")
    func videoEntero() {
        let fragmento = FragmentoDeVideo(rango: nil, duracionDelVideo: 12)

        #expect(fragmento.inicio == 0)
        #expect(fragmento.fin == 12)
        #expect(fragmento.relativo(5) == 5)
    }

    @Test("Con recorte, los tiempos se cuentan desde su comienzo y no se salen de él")
    func conRecorte() {
        let fragmento = FragmentoDeVideo(rango: 4...10, duracionDelVideo: 12)

        #expect(fragmento.duracion == 6)
        #expect(fragmento.limitar(1) == 4)
        #expect(fragmento.limitar(11) == 10)
        #expect(fragmento.relativo(5.5) == 1.5)
        #expect(fragmento.relativo(0) == 0)
        #expect(!fragmento.contiene(3.9))
        #expect(fragmento.contiene(4))
    }

    @Test("Un rango que se pasa del video se ajusta, y uno que queda vacío se ignora")
    func rangosRaros() {
        #expect(FragmentoDeVideo(rango: 4...99, duracionDelVideo: 12).fin == 12)
        #expect(FragmentoDeVideo(rango: 20...30, duracionDelVideo: 12) == FragmentoDeVideo(rango: nil, duracionDelVideo: 12))
        // Antes de conocer la duración del video, el recorte ya sirve para no salirse.
        #expect(FragmentoDeVideo(rango: 4...10, duracionDelVideo: 0).fin == 10)
    }

    @Test("El gráfico empieza en el comienzo del recorte y arrastrar no sale de él")
    func grafico() {
        let geometria = GeometriaDelGrafico(duracion: 6, rangoDeAltura: 0...1, tamaño: CGSize(width: 300, height: 100), inicio: 4)

        #expect(geometria.x(paraTiempo: 4) == 0)
        #expect(geometria.x(paraTiempo: 7) == 150)
        #expect(geometria.x(paraTiempo: 10) == 300)
        #expect(geometria.tiempo(paraX: -20) == 4)
        #expect(geometria.tiempo(paraX: 150) == 7)
        #expect(geometria.tiempo(paraX: 900) == 10)
    }

    @Test("El resumen del visor de banca cuenta los tiempos desde el comienzo del fragmento")
    func resumenDeBanca() throws {
        guard case .success(let evaluado) = evaluarBanca(DatosRealesBanca.pausaClara) else {
            Issue.record("Los datos de prueba tienen que poder analizarse")
            return
        }
        let desde = evaluado.segmento.inicio - 1
        let modelo = ModeloDeBancaVisual(seguimiento: DatosRealesBanca.pausaClara, duracionDelVideo: 20, rango: desde...(evaluado.segmento.fin + 1))

        let esperado = String(format: "Tramo analizado: 1.0 s a %.1f s.", evaluado.segmento.fin - desde)
        #expect(modelo.resumen.contains(esperado))
    }

    @Test("El aviso del resultado usa los mismos tiempos que el visor")
    func resumenDelAviso() {
        let segmento = SegmentoDeIntento(inicio: 5, fin: 8, tiempoDelExtremo: 6, recorrido: 1, ascensoCompleto: true, repeticionesDetectadas: 1)
        let resultado = ResultadoDelAnalisis(validacion: ResultadoValidacion(reglas: []), segmento: segmento, duracionDelVideo: 12, rango: 4...10)

        #expect(resultado.resumen.contains("1.0 s a 4.0 s (de 6.0 s recortados)"))
    }

    @Test("El recorte de las poses se recupera con el análisis")
    func rangoDeLasPoses() throws {
        let almacen = AlmacenDePoses(directorio: FileManager.default.temporaryDirectory.appending(path: "RangoPoses-\(UUID().uuidString)"))
        let conRecorte = UUID()
        let sinRecorte = UUID()
        let extraccion = DatosReales.extraccion(DatosReales.sentadillaValida)

        try almacen.guardar(extraccion, rango: 1...4, para: conRecorte)
        try almacen.guardar(extraccion, para: sinRecorte)

        #expect(almacen.cargarRango(para: conRecorte) == 1...4)
        #expect(almacen.cargarRango(para: sinRecorte) == nil)
    }

    @Test("Un seguimiento guardado antes del recorte se sigue pudiendo abrir")
    func bancaAnterior() throws {
        let anterior = BancaGuardada(
            marcas: MarcasDeBanca(tiempo: 0, discoCercano: CGRect(x: 0, y: 0, width: 0.1, height: 0.1)),
            seguimiento: DatosRealesBanca.pausaClara
        )
        // Sin rango no se escribe la clave: es el mismo formato que antes.
        let datos = try JSONEncoder().encode(anterior)
        #expect(!String(decoding: datos, as: UTF8.self).contains("rangoAnalizado"))

        let leido = try JSONDecoder().decode(BancaGuardada.self, from: datos)

        #expect(leido.rango == nil)
        #expect(leido == anterior)
    }
}
