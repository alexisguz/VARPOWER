import CoreData
import CoreGraphics
import Foundation
import Testing
@testable import VARPOWER

@Suite("Detalle guardado del resultado")
struct DetalleDelResultadoTests {

    private let resultado = ResultadoValidacion(
        reglas: [
            EvaluacionDeRegla(.pausaEnPecho, .cumple),
            EvaluacionDeRegla(.descensoEnLaSubida, .noEvaluable),
            EvaluacionDeRegla(.gluteosEnBanco, .noCumple(.gluteosDespegados(diferenciaAltura: 0.12)))
        ],
        advertencias: [.barraNoVolvioALaPlataforma(diferencia: 0.3)]
    )

    @Test("Guarda y recupera el estado de cada regla, en orden, con los avisos y los datos del tramo")
    func idaYVuelta() throws {
        let original = DetalleDelResultado(resultado, repeticionesDetectadas: 3, ascensoCompleto: false)

        let recuperado = try #require(DetalleDelResultado(texto: original.comoTexto()))

        #expect(recuperado == original)
        #expect(recuperado.reglas.map(\.regla) == [.pausaEnPecho, .descensoEnLaSubida, .gluteosEnBanco])
        #expect(recuperado.reglas(en: .cumple) == [.pausaEnPecho])
        #expect(recuperado.reglas(en: .noEvaluable) == [.descensoEnLaSubida])
        #expect(recuperado.reglas(en: .noCumple) == [.gluteosEnBanco])
    }

    @Test("Si el texto falta o no se entiende por completo, no hay detalle", arguments: [
        nil,
        "",
        "no es JSON",
        #"{"version":2,"reglas":[{"regla":"rebote","estado":"cumple"}],"advertencias":[],"repeticionesDetectadas":1,"ascensoCompleto":true}"#,
        #"{"version":1,"reglas":[],"advertencias":[],"repeticionesDetectadas":1,"ascensoCompleto":true}"#,
        #"{"version":1,"reglas":[{"regla":"otraRegla","estado":"cumple"}],"advertencias":[],"repeticionesDetectadas":1,"ascensoCompleto":true}"#,
        #"{"version":1,"reglas":[{"regla":"rebote","estado":"cumple"}],"advertencias":[{"tipo":"otroAviso","valor":1}],"repeticionesDetectadas":1,"ascensoCompleto":true}"#
    ])
    func textoInvalido(texto: String?) {
        #expect(DetalleDelResultado(texto: texto) == nil)
    }

    @Test("Cada falta sabe a qué regla pertenece")
    func reglaDeCadaFalta() {
        let faltas: [ViolacionRegla] = [
            .profundidadInsuficiente(deficit: 0.1), .reboteEnFondo, .bloqueoIncompleto(anguloDetectado: 150),
            .barraSoltada(alturaSobreLaCadera: 0.5), .sinPausaEnPecho(tiempoReal: 0.4),
            .descensoEnLaSubida(caida: 0.1, ladoLejano: true), .gluteosDespegados(diferenciaAltura: 0.1)
        ]
        #expect(Set(faltas.compactMap(\.regla)) == Set(ReglaIPF.allCases))
        #expect(ViolacionRegla.datosInsuficientes.regla == nil)
    }

    @Test("La medición no repite el nombre de la falta")
    func medicion() {
        #expect(ViolacionRegla.gluteosDespegados(diferenciaAltura: 0.12).medicion == "La cadera subió un 12% del diámetro del disco.")
        #expect(ViolacionRegla.sinPausaEnPecho(tiempoReal: 0.4).medicion == "La barra estuvo quieta 0.4 s.")
        #expect(ViolacionRegla.datosInsuficientes.medicion == ViolacionRegla.datosInsuficientes.descripcion)
    }

    @Test("Todas las reglas tienen un consejo y una indicación para medirlas")
    func textos() {
        for regla in ReglaIPF.allCases {
            #expect(!regla.consejo.isEmpty)
            #expect(!regla.comoMedirla.isEmpty)
        }
    }
}

@MainActor
@Suite("Pantalla de resultado", .serialized)
struct ModeloDeResultadoTests {

    let context: NSManagedObjectContext
    let video: Video

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        let atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "resultado@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        video = Video(entity: NSEntityDescription.entity(forEntityName: "Video", in: context)!, insertInto: context)
        video.id = UUID()
        video.urlLocal = "video.mov"
        video.fechaCaptura = Date()
        video.duracionSegundos = 10
        video.atleta = atleta
        try context.save()
    }

    private func guardar(
        _ reglas: [EvaluacionDeRegla],
        advertencias: [AdvertenciaRegla] = [],
        tipo: TipoLevantamiento = .pressBanca,
        repeticiones: Int = 1,
        ascensoCompleto: Bool = true
    ) throws -> Intento {
        try AnalisisService(context: context).guardarAnalisis(
            resultado: ResultadoValidacion(reglas: reglas, advertencias: advertencias),
            video: video,
            tipo: tipo,
            repeticionesDetectadas: repeticiones,
            ascensoCompleto: ascensoCompleto
        )
        return try #require(video.intento)
    }

    @Test("Un levantamiento válido muestra todas las reglas cumplidas y propone ver el video")
    func valido() throws {
        let intento = try guardar([
            EvaluacionDeRegla(.pausaEnPecho, .cumple),
            EvaluacionDeRegla(.descensoEnLaSubida, .cumple),
            EvaluacionDeRegla(.gluteosEnBanco, .cumple)
        ])

        let modelo = try #require(ModeloDeResultado(intento: intento))

        #expect(modelo.veredicto == .valido)
        #expect(modelo.titulo == "Válido")
        #expect(modelo.cumplidas == [.pausaEnPecho, .descensoEnLaSubida, .gluteosEnBanco])
        #expect(modelo.faltas.isEmpty && modelo.sinEvaluar.isEmpty && modelo.avisos.isEmpty && modelo.notas.isEmpty)
        #expect(modelo.explicacion == nil)
        #expect(!modelo.sinDetalle)
        #expect(modelo.accionPrincipal(hayVideoDelResultado: true) == .verVideo)
        #expect(modelo.accionPrincipal(hayVideoDelResultado: false) == .volverAAnalizar)
    }

    @Test("Un nulo muestra las faltas en el orden de las reglas, con su momento, separadas de lo cumplido")
    func nulo() throws {
        let intento = try guardar([
            EvaluacionDeRegla(.pausaEnPecho, .noCumple(.sinPausaEnPecho(tiempoReal: 0.3))),
            EvaluacionDeRegla(.descensoEnLaSubida, .cumple),
            EvaluacionDeRegla(.gluteosEnBanco, .noCumple(.gluteosDespegados(diferenciaAltura: 0.12)))
        ])

        let modelo = try #require(ModeloDeResultado(intento: intento, momentos: [.gluteosEnBanco: 6.5]))

        #expect(modelo.titulo == "Nulo")
        #expect(modelo.faltas.map(\.regla) == [.pausaEnPecho, .gluteosEnBanco])
        #expect(modelo.faltas.map(\.momento) == [nil, 6.5])
        #expect(modelo.faltas.last?.violacion == .gluteosDespegados(diferenciaAltura: 0.12))
        #expect(modelo.cumplidas == [.descensoEnLaSubida])
        #expect(modelo.accionPrincipal(hayVideoDelResultado: true) == .verVideo)
    }

    @Test("Un incompleto no se declara válido y propone volver a analizar")
    func incompleto() throws {
        let intento = try guardar([
            EvaluacionDeRegla(.pausaEnPecho, .cumple),
            EvaluacionDeRegla(.gluteosEnBanco, .noEvaluable)
        ])

        let modelo = try #require(ModeloDeResultado(intento: intento))

        #expect(modelo.titulo == "Incompleto")
        #expect(modelo.sinEvaluar == [.gluteosEnBanco])
        #expect(modelo.cumplidas == [.pausaEnPecho])
        #expect(modelo.explicacion?.contains("no se puede confirmar") == true)
        #expect(modelo.accionPrincipal(hayVideoDelResultado: true) == .volverAAnalizar)
    }

    @Test("Los avisos se conservan y cambian el título del válido; las repeticiones son solo una nota")
    func avisos() throws {
        let intento = try guardar(
            [EvaluacionDeRegla(.bloqueoDeRodillas, .cumple)],
            advertencias: [.barraNoVolvioALaPlataforma(diferencia: 0.3)],
            tipo: .pesoMuerto,
            repeticiones: 3,
            ascensoCompleto: false
        )

        let modelo = try #require(ModeloDeResultado(intento: intento))

        #expect(modelo.veredicto == .valido)
        #expect(modelo.titulo == "Válido, con puntos para revisar")
        #expect(modelo.avisos.count == 2)
        #expect(modelo.notas.first?.contains("3 repeticiones") == true)

        let soloRepeticiones = try #require(ModeloDeResultado(intento: try guardarDeNuevo(repeticiones: 2)))
        #expect(soloRepeticiones.titulo == "Válido")
        #expect(soloRepeticiones.notas.count == 1)
    }

    private func guardarDeNuevo(repeticiones: Int) throws -> Intento {
        context.delete(try #require(video.intento))
        try context.save()
        return try guardar([EvaluacionDeRegla(.profundidad, .cumple)], tipo: .sentadilla, repeticiones: repeticiones)
    }

    @Test("Un análisis sin detalle no da ninguna regla por cumplida")
    func sinDetalle() throws {
        let intento = try guardar([
            EvaluacionDeRegla(.pausaEnPecho, .noCumple(.sinPausaEnPecho(tiempoReal: 0.3))),
            EvaluacionDeRegla(.descensoEnLaSubida, .cumple),
            EvaluacionDeRegla(.gluteosEnBanco, .noEvaluable)
        ])
        intento.detalle = nil   // como los guardados antes de la versión 3 del modelo

        let modelo = try #require(ModeloDeResultado(intento: intento))

        #expect(modelo.sinDetalle)
        #expect(modelo.cumplidas.isEmpty)
        #expect(modelo.veredicto == .nulo)
        #expect(modelo.faltas.map(\.regla) == [.pausaEnPecho])
        #expect(modelo.sinEvaluar == [.gluteosEnBanco])
    }

    @Test("Un análisis válido sin detalle sigue siendo válido, sin lista de reglas")
    func validoSinDetalle() throws {
        let intento = try guardar([EvaluacionDeRegla(.profundidad, .cumple)], tipo: .sentadilla)
        intento.detalle = nil

        let modelo = try #require(ModeloDeResultado(intento: intento))

        #expect(modelo.veredicto == .valido)
        #expect(modelo.cumplidas.isEmpty)
        #expect(modelo.sinDetalle)
    }
}

@MainActor
@Suite("Resultado y video guardado", .serialized)
struct VideoDelResultadoTests {

    let context: NSManagedObjectContext
    let atleta: Atleta
    let carpeta: URL
    let videoService: VideoService

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        carpeta = FileManager.default.temporaryDirectory.appending(path: "ResultadoTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        videoService = VideoService(context: context, directorio: carpeta.appending(path: "Videos"), medidor: MedidorDePrueba())

        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "video@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    private let marcas = MarcasDeBanca(
        tiempo: 0,
        discoCercano: CGRect(x: 0.05, y: 0.44, width: 0.3, height: 0.16),
        discoLejano: CGRect(x: 0.34, y: 0.43, width: 0.13, height: 0.1),
        cadera: CGRect(x: 0.5, y: 0.41, width: 0.15, height: 0.05)
    )

    private func videoAnalizado(_ seguimiento: SeguimientoDeBanca) async throws -> Video {
        let origen = carpeta.appending(path: "origen-\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: origen)
        let video = try await videoService.importarVideo(desde: origen, de: atleta, moverArchivo: true)
        try await AnalizarVideoService(context: context, videoService: videoService, seguidor: SeguidorFalso(seguimiento: seguimiento))
            .analizarBanca(video, marcas: marcas)
        return video
    }

    @Test("Con lo guardado del mismo análisis, cada falta marcada se puede ubicar en el video")
    func ubicaLasFaltas() async throws {
        let video = try await videoAnalizado(DatosRealesBanca.descensoAlSubir)

        let encontrado = VideoDelResultado.buscar(para: video, en: videoService.directorio)

        #expect(encontrado.esDeEsteResultado)
        let intento = try #require(video.intento)
        let modelo = try #require(ModeloDeResultado(intento: intento, momentos: encontrado.momentos))
        #expect(!modelo.faltas.isEmpty)
        for falta in modelo.faltas {
            let momento = try #require(falta.momento)
            #expect(momento >= intento.inicioSegundos && momento <= intento.finSegundos)
        }
        #expect(!modelo.sinDetalle)
    }

    @Test("Si el video guardado es de otro intento, no se ubica ninguna falta")
    func otroIntento() async throws {
        let video = try await videoAnalizado(DatosRealesBanca.descensoAlSubir)
        let intento = try #require(video.intento)
        intento.finSegundos += 1   // lo guardado ya no es lo que dio este resultado

        let encontrado = VideoDelResultado.buscar(para: video, en: videoService.directorio)

        #expect(encontrado == .noCoincide)
        #expect(encontrado.momentos.isEmpty)
        #expect(encontrado.hayAlgoParaVer && !encontrado.esDeEsteResultado)
    }

    @Test("Un resultado de sentadilla con un seguimiento de banca guardado no coincide")
    func otroLevantamiento() async throws {
        let video = try await videoAnalizado(DatosRealesBanca.descensoAlSubir)
        try #require(video.intento).tipoLevantamiento = TipoLevantamiento.sentadilla.rawValue

        #expect(VideoDelResultado.buscar(para: video, en: videoService.directorio) == .noCoincide)
    }

    @Test("Sin archivos guardados no hay nada para ver")
    func sinArchivos() async throws {
        let video = try await videoAnalizado(DatosRealesBanca.pausaClara)
        AlmacenDeBanca(directorio: videoService.directorio).eliminar(para: video.id)

        #expect(VideoDelResultado.buscar(para: video, en: videoService.directorio) == .noHay)
    }
}

@MainActor
@Suite("Migración a la versión 3 del modelo", .serialized)
struct MigracionDelDetalleTests {

    @Test("Un análisis guardado con la versión 2 se conserva, sin detalle")
    func migracion() throws {
        let carpetaDelModelo = try #require(Bundle.main.url(forResource: "VARPOWER", withExtension: "momd"))
        let versionDos = try #require(NSManagedObjectModel(contentsOf: carpetaDelModelo.appending(path: "VARPOWER 2.mom")))
        let actual = try #require(NSManagedObjectModel(contentsOf: carpetaDelModelo))
        #expect(versionDos.entitiesByName["Intento"]?.attributesByName["detalle"] == nil)
        #expect(actual.entitiesByName["Intento"]?.attributesByName["detalle"] != nil)

        let carpeta = FileManager.default.temporaryDirectory.appending(path: "Migracion3-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let base = carpeta.appending(path: "base.sqlite")

        for entidad in versionDos.entities { entidad.managedObjectClassName = "NSManagedObject" }
        let viejo = NSPersistentStoreCoordinator(managedObjectModel: versionDos)
        let almacenViejo = try viejo.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: base)
        let contextoViejo = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        contextoViejo.persistentStoreCoordinator = viejo

        func nuevoObjeto(_ entidad: String, _ valores: [String: Any]) -> NSManagedObject {
            let objeto = NSEntityDescription.insertNewObject(forEntityName: entidad, into: contextoViejo)
            for (clave, valor) in valores { objeto.setValue(valor, forKey: clave) }
            return objeto
        }
        let atleta = nuevoObjeto("Atleta", [
            "id": UUID(), "nombre": "Ana", "apellido": "Prueba", "email": "ana@test.com",
            "passwordHash": "hash", "fechaNacimiento": Date(), "sexo": true
        ])
        let video = nuevoObjeto("Video", [
            "id": UUID(), "urlLocal": "video.mov", "fechaCaptura": Date(), "duracionSegundos": 10.0, "atleta": atleta
        ])
        let intento = nuevoObjeto("Intento", [
            "id": UUID(), "tipoLevantamiento": "pressBanca", "timestamp": Date(), "esValido": false,
            "reglasNoEvaluables": "gluteosEnBanco", "video": video
        ])
        _ = nuevoObjeto("ViolacionFaltaPausa", ["id": UUID(), "tiempoReal": 0.4, "intento": intento])
        try contextoViejo.save()
        try viejo.remove(almacenViejo)

        let nuevo = NSPersistentStoreCoordinator(managedObjectModel: actual)
        try nuevo.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: base, options: [
            NSMigratePersistentStoresAutomaticallyOption: true,
            NSInferMappingModelAutomaticallyOption: true
        ])
        let contextoNuevo = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        contextoNuevo.persistentStoreCoordinator = nuevo

        let pedido = NSFetchRequest<NSDictionary>(entityName: "Intento")
        pedido.resultType = .dictionaryResultType
        let intentos = try contextoNuevo.fetch(pedido)
        #expect(intentos.count == 1)
        #expect(intentos.first?["reglasNoEvaluables"] as? String == "gluteosEnBanco")
        #expect(intentos.first?["detalle"] == nil)
        let faltas = NSFetchRequest<NSDictionary>(entityName: "ViolacionFaltaPausa")
        faltas.resultType = .dictionaryResultType
        #expect(try contextoNuevo.fetch(faltas).first?["tiempoReal"] as? Double == 0.4)
    }
}
