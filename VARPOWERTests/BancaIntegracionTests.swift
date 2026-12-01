import CoreData
import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

/// Seguidor falso: devuelve un seguimiento ya armado (Vision no se puede usar en los tests).
nonisolated struct SeguidorFalso: SeguidorDeBanca {
    let seguimiento: SeguimientoDeBanca

    func seguir(en url: URL, marcas: MarcasDeBanca, hasta: TimeInterval?, fpsMaximo: Double) async throws -> SeguimientoDeBanca {
        // Como el real: no entrega posiciones posteriores al final pedido.
        guard let hasta else { return seguimiento }
        return SeguimientoDeBanca(
            diametroDelDisco: seguimiento.diametroDelDisco,
            discoCercano: seguimiento.discoCercano.filter { $0.tiempo <= hasta },
            discoLejano: seguimiento.discoLejano.filter { $0.tiempo <= hasta },
            cadera: seguimiento.cadera.filter { $0.tiempo <= hasta }
        )
    }
}

private let marcasDePrueba = MarcasDeBanca(
    tiempo: 0,
    discoCercano: CGRect(x: 0.05, y: 0.44, width: 0.3, height: 0.16),
    discoLejano: CGRect(x: 0.34, y: 0.43, width: 0.13, height: 0.1),
    cadera: CGRect(x: 0.5, y: 0.41, width: 0.15, height: 0.05)
)

@MainActor
@Suite("Análisis de banca: caso de uso completo", .serialized)
struct AnalizarBancaTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "BancaTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "banca@test.com"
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

    private func servicio(_ seguimiento: SeguimientoDeBanca) -> AnalizarVideoService {
        AnalizarVideoService(context: context, videoService: videoService, seguidor: SeguidorFalso(seguimiento: seguimiento))
    }

    @Test("Un intento nulo se guarda con su violación, y el seguimiento queda para el visor")
    func guardaNulo() async throws {
        let video = try await videoImportado()
        let analizador = servicio(DatosRealesBanca.descensoAlSubir)

        let resultado = try await analizador.analizarBanca(video, marcas: marcasDePrueba)

        #expect(resultado.validacion.veredicto == .nulo)
        let intento = try #require(video.intento)
        #expect(!intento.esValido)
        #expect(intento.tipoLevantamiento == "pressBanca")
        #expect(intento.noEvaluables.isEmpty)
        let violaciones = ViolacionMapper.violacionesDeDominio(intento.violaciones)
        #expect(violaciones.count == 1)
        #expect(violaciones.first == resultado.validacion.violaciones.first)
        let guardada = try #require(analizador.almacenDeBanca.cargar(para: video.id))
        #expect(guardada.marcas == marcasDePrueba)
        #expect(guardada.seguimiento == DatosRealesBanca.descensoAlSubir)
    }

    @Test("Sin cadera, el intento se guarda como incompleto: no válido y sin faltas")
    func guardaIncompleto() async throws {
        let video = try await videoImportado()
        var seguimiento = DatosRealesBanca.pausaClara
        seguimiento.cadera = []

        let resultado = try await servicio(seguimiento).analizarBanca(video, marcas: marcasDePrueba)

        #expect(resultado.validacion.veredicto == .incompleto)
        let intento = try #require(video.intento)
        let pantalla = try #require(ModeloDeResultado(intento: intento))
        #expect(pantalla.titulo == "Incompleto")
        #expect(pantalla.sinEvaluar == [.gluteosEnBanco])
        #expect(pantalla.cumplidas.contains(.pausaEnPecho))
        #expect(!intento.esValido)
        #expect(intento.noEvaluables == [.gluteosEnBanco])
        #expect(intento.violaciones?.count == 0)
    }

    @Test("Analizar como banca reemplaza las poses guardadas, y al revés")
    func unSoloAnalisisGuardado() async throws {
        let video = try await videoImportado()
        let extraccion = DatosReales.extraccion(DatosReales.sentadillaValida)
        let analizador = AnalizarVideoService(context: context, videoService: videoService, extractor: ExtractorFalso(extraccion: extraccion),
                                              seguidor: SeguidorFalso(seguimiento: DatosRealesBanca.pausaClara))

        try await analizador.analizar(video, tipo: .sentadilla)
        try await analizador.analizarBanca(video, marcas: marcasDePrueba)
        #expect(!analizador.almacenDePoses.existe(para: video.id))
        #expect(analizador.almacenDeBanca.existe(para: video.id))

        try await analizador.analizar(video, tipo: .sentadilla)
        #expect(analizador.almacenDePoses.existe(para: video.id))
        #expect(!analizador.almacenDeBanca.existe(para: video.id))
    }

    @Test("Eliminar el video borra también el seguimiento")
    func eliminar() async throws {
        let video = try await videoImportado()
        let analizador = servicio(DatosRealesBanca.pausaClara)
        try await analizador.analizarBanca(video, marcas: marcasDePrueba)
        let id = video.id

        try videoService.eliminarVideo(video)

        #expect(!analizador.almacenDeBanca.existe(para: id))
    }

    @Test("La banca no se puede analizar sin marcas")
    func sinMarcas() async throws {
        let video = try await videoImportado()

        await #expect(throws: ErrorDeAnalisis.faltanMarcas) {
            try await servicio(DatosRealesBanca.pausaClara).analizar(video, tipo: .pressBanca)
        }
        #expect(video.intento == nil)
    }

    @Test("Si no hay repetición, se explica y no se guarda un intento")
    func sinRepeticion() async throws {
        let video = try await videoImportado()
        var primeros = DatosRealesBanca.pausaClara
        primeros = SeguimientoDeBanca(diametroDelDisco: primeros.diametroDelDisco, discoCercano: Array(primeros.discoCercano.prefix(40)))
        let analizador = servicio(primeros)

        await #expect(throws: ErrorDeAnalisis.movimientoNoDetectado(.pressBanca)) {
            try await analizador.analizarBanca(video, marcas: marcasDePrueba)
        }
        #expect(video.intento == nil)
        #expect(analizador.almacenDeBanca.existe(para: video.id))   // para poder ver por qué
    }
}

@MainActor
@Suite("Marcado de banca")
struct MarcadoDeBancaTests {

    private let caja = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2)

    @Test("Se marca en orden y al final salen las marcas")
    func enOrden() throws {
        var marcado = MarcadoDeBanca()
        #expect(marcado.paso == .discoCercano && !marcado.empezado)
        #expect(marcado.marcas(enElSegundo: 1) == nil)

        marcado.marcar(caja)
        marcado.marcar(caja.offsetBy(dx: 0.3, dy: 0))
        marcado.marcar(caja.offsetBy(dx: 0.5, dy: 0))

        let marcas = try #require(marcado.marcas(enElSegundo: 2.5))
        #expect(marcas.tiempo == 2.5)
        #expect(marcas.discoCercano == caja)
        #expect(marcas.discoLejano == caja.offsetBy(dx: 0.3, dy: 0))
        #expect(marcas.cadera == caja.offsetBy(dx: 0.5, dy: 0))
    }

    @Test("El disco cercano no se puede omitir; los otros dos sí")
    func omitir() throws {
        var marcado = MarcadoDeBanca()
        marcado.omitir()
        #expect(marcado.paso == .discoCercano)

        marcado.marcar(caja)
        marcado.omitir()
        marcado.omitir()

        let marcas = try #require(marcado.marcas(enElSegundo: 0))
        #expect(marcas.discoLejano == nil && marcas.cadera == nil)
    }

    @Test("Un toque o un recuadro diminuto no se toma como marca")
    func diminuto() {
        var marcado = MarcadoDeBanca()

        let aceptado = marcado.marcar(CGRect(x: 0.5, y: 0.5, width: 0.005, height: 0.2))

        #expect(!aceptado)
        #expect(marcado.paso == .discoCercano)
    }

    @Test("Volver a marcar empieza de cero")
    func reiniciar() {
        var marcado = MarcadoDeBanca()
        marcado.marcar(caja)
        marcado.reiniciar()

        #expect(marcado == MarcadoDeBanca())
    }

    // El video ocupa un rectángulo de 200×400 que empieza en (50, 10) de la vista.
    private let video = CGRect(x: 50, y: 10, width: 200, height: 400)

    @Test("Un arrastre en la pantalla se convierte a coordenadas con el origen abajo, en cualquier dirección")
    func arrastre() {
        let esperada = CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)

        let normal = GeometriaDeMarcado.caja(desde: CGPoint(x: 100, y: 110), hasta: CGPoint(x: 200, y: 210), en: video)
        let invertido = GeometriaDeMarcado.caja(desde: CGPoint(x: 200, y: 210), hasta: CGPoint(x: 100, y: 110), en: video)

        for caja in [normal, invertido] {
            #expect(abs(caja.minX - esperada.minX) < 1e-9 && abs(caja.minY - esperada.minY) < 1e-9)
            #expect(abs(caja.width - esperada.width) < 1e-9 && abs(caja.height - esperada.height) < 1e-9)
        }
        let devuelta = GeometriaDeMarcado.rectangulo(normal, en: video)
        #expect(abs(devuelta.minX - 100) < 1e-6 && abs(devuelta.minY - 110) < 1e-6)
        #expect(abs(devuelta.width - 100) < 1e-6 && abs(devuelta.height - 100) < 1e-6)
    }

    @Test("Lo que se arrastra fuera del video se recorta al borde")
    func fueraDelVideo() {
        let caja = GeometriaDeMarcado.caja(desde: CGPoint(x: 0, y: 0), hasta: CGPoint(x: 400, y: 500), en: video)

        #expect(caja == CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

/// La app ya instalada tiene la base en la versión 1 del modelo: abrirla con la versión 2 no puede fallar.
@MainActor
@Suite("Migración del modelo de datos", .serialized)
struct MigracionDelModeloTests {

    @Test("Una base de la versión 1 se abre con la versión actual y conserva sus datos")
    func migracion() throws {
        let carpetaDelModelo = try #require(Bundle.main.url(forResource: "VARPOWER", withExtension: "momd"))
        let versionUno = try #require(NSManagedObjectModel(contentsOf: carpetaDelModelo.appending(path: "VARPOWER.mom")))
        let actual = try #require(NSManagedObjectModel(contentsOf: carpetaDelModelo))
        #expect(versionUno.entitiesByName["ViolacionDescensoEnSubida"] == nil)

        let carpeta = FileManager.default.temporaryDirectory.appending(path: "Migracion-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let base = carpeta.appending(path: "base.sqlite")

        // Se escribe con el modelo viejo, usando objetos genéricos para no mezclar las clases de las dos versiones.
        for entidad in versionUno.entities { entidad.managedObjectClassName = "NSManagedObject" }
        let viejo = NSPersistentStoreCoordinator(managedObjectModel: versionUno)
        let almacenViejo = try viejo.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: base)
        let contextoViejo = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        contextoViejo.persistentStoreCoordinator = viejo
        let atleta = NSEntityDescription.insertNewObject(forEntityName: "Atleta", into: contextoViejo)
        for (clave, valor) in ["nombre": "Ana", "apellido": "Prueba", "email": "ana@test.com", "passwordHash": "hash"] {
            atleta.setValue(valor, forKey: clave)
        }
        atleta.setValue(UUID(), forKey: "id")
        atleta.setValue(Date(), forKey: "fechaNacimiento")
        atleta.setValue(true, forKey: "sexo")
        try contextoViejo.save()
        try viejo.remove(almacenViejo)

        let nuevo = NSPersistentStoreCoordinator(managedObjectModel: actual)
        try nuevo.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: base, options: [
            NSMigratePersistentStoresAutomaticallyOption: true,
            NSInferMappingModelAutomaticallyOption: true
        ])
        let contextoNuevo = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        contextoNuevo.persistentStoreCoordinator = nuevo

        let pedido = NSFetchRequest<NSDictionary>(entityName: "Atleta")
        pedido.resultType = .dictionaryResultType
        let atletas = try contextoNuevo.fetch(pedido)
        #expect(atletas.count == 1)
        #expect(atletas.first?["email"] as? String == "ana@test.com")
    }
}
