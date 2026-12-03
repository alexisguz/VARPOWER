import CoreData
import Foundation
import Testing
@testable import VARPOWER

@Suite("Peso del levantamiento")
struct PesoDelLevantamientoTests {

    @Test("Se lee con coma o punto, y se rechaza lo que no sirve", arguments: [
        ("80", 80.0), ("62,5", 62.5), ("62.5", 62.5), (" 100 ", 100.0), ("500", 500.0), ("0,25", 0.25)
    ])
    func interpretaBien(texto: String, esperado: Double) {
        #expect(PesoDelLevantamiento.interpretar(texto) == esperado)
    }

    @Test("Vacío, cero, negativo, letras o más de 500 kg no son un peso válido", arguments: [
        "", "   ", "0", "-5", "abc", "80kg", "500,1", "1000", "nan", "inf"
    ])
    func rechazaLoInvalido(texto: String) {
        #expect(PesoDelLevantamiento.interpretar(texto) == nil)
    }

    @Test("Se muestra con coma decimal y sin ceros de más")
    func texto() {
        #expect(PesoDelLevantamiento.texto(80) == "80 kg")
        #expect(PesoDelLevantamiento.texto(62.5) == "62,5 kg")
        #expect(PesoDelLevantamiento.texto(102.25) == "102,25 kg")
    }
}

@Suite("Modelo del inicio")
struct ModeloDeInicioTests {

    private func fila(_ tipo: TipoLevantamiento?, _ veredicto: Veredicto?, dias: Double, peso: Double? = nil) -> FilaDelHistorial {
        FilaDelHistorial(id: UUID(), tipo: tipo, fecha: Date(timeIntervalSince1970: 1_000_000 - dias * 86_400), pesoKg: peso, veredicto: veredicto)
    }

    private var ejemplo: ModeloDeInicio {
        ModeloDeInicio(filas: [
            fila(.sentadilla, .valido, dias: 3),
            fila(.pressBanca, .nulo, dias: 1, peso: 80),
            fila(.pressBanca, .valido, dias: 5),
            fila(.pesoMuerto, .incompleto, dias: 2),
            fila(nil, nil, dias: 0)
        ])
    }

    @Test("Los videos van del más nuevo al más viejo")
    func orden() {
        let fechas = ejemplo.filas.map(\.fecha)
        #expect(fechas == fechas.sorted(by: >))
    }

    @Test("El resumen cuenta solo lo analizado; el incompleto no es ni válido ni nulo")
    func resumenGeneral() {
        #expect(ejemplo.resumen(de: nil) == ResumenDelHistorial(intentos: 4, validos: 2, nulos: 1))
    }

    @Test("Con un levantamiento elegido, la lista y el resumen son solo de ese")
    func filtro() {
        #expect(ejemplo.filas(de: .pressBanca).count == 2)
        #expect(ejemplo.resumen(de: .pressBanca) == ResumenDelHistorial(intentos: 2, validos: 1, nulos: 1))
        #expect(ejemplo.resumen(de: .sentadilla) == ResumenDelHistorial(intentos: 1, validos: 1, nulos: 0))
    }

    @Test("Los videos sin analizar solo aparecen en 'Todos'")
    func sinAnalizar() {
        #expect(ejemplo.filas(de: nil).contains { !$0.estaAnalizado })
        for tipo in TipoLevantamiento.todos {
            #expect(ejemplo.filas(de: tipo).allSatisfy { $0.estaAnalizado })
        }
    }

    @Test("Una fila sin análisis se llama 'Video importado'; con análisis, por su levantamiento")
    func titulos() {
        #expect(fila(nil, nil, dias: 0).titulo == "Video importado")
        #expect(fila(.pesoMuerto, .nulo, dias: 0).titulo == "Peso muerto")
        #expect(fila(.pressBanca, .nulo, dias: 0, peso: 62.5).pesoTexto == "62,5 kg")
        #expect(fila(.pressBanca, .nulo, dias: 0).pesoTexto == nil)
    }

    @Test("Sin videos, todo en cero")
    func vacio() {
        let modelo = ModeloDeInicio(filas: [])
        #expect(modelo.filas.isEmpty)
        #expect(modelo.resumen(de: nil) == ResumenDelHistorial())
    }
}

@MainActor
@Suite("Inicio con datos guardados", .serialized)
struct InicioConDatosTests {

    let context: NSManagedObjectContext
    let atleta: Atleta

    init() throws {
        context = PersistenceController(inMemory: true).container.viewContext
        atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = "inicio@test.com"
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80
        try context.save()
    }

    private func nuevoVideo(peso: Double?, fecha: Date) -> Video {
        let video = Video(entity: NSEntityDescription.entity(forEntityName: "Video", in: context)!, insertInto: context)
        video.id = UUID()
        video.urlLocal = "\(video.id).mov"
        video.fechaCaptura = fecha
        video.duracionSegundos = 10
        video.pesoEnKilos = peso
        video.atleta = atleta
        return video
    }

    @Test("Un video con análisis muestra su levantamiento, el peso y el veredicto; uno sin análisis, solo el peso")
    func desdeCoreData() throws {
        let analizado = nuevoVideo(peso: 100, fecha: Date())
        let pendiente = nuevoVideo(peso: nil, fecha: Date().addingTimeInterval(-60))
        try AnalisisService(context: context).guardarAnalisis(
            resultado: .conFaltas([.reboteEnFondo]), video: analizado, tipo: .sentadilla
        )
        try context.save()

        let modelo = ModeloDeInicio(videos: [analizado, pendiente])

        #expect(modelo.filas.count == 2)
        let primera = try #require(modelo.filas.first { $0.id == analizado.id })
        #expect(primera.tipo == .sentadilla)
        #expect(primera.veredicto == .nulo)
        #expect(primera.pesoTexto == "100 kg")
        let segunda = try #require(modelo.filas.first { $0.id == pendiente.id })
        #expect(!segunda.estaAnalizado)
        #expect(segunda.pesoTexto == nil)
    }
}

/// Un video guardado antes de que existiera el peso sigue ahí, sin peso, al abrir la base con la versión 4.
@Suite("Migración del peso")
struct MigracionDelPesoTests {

    @Test("Un video de la versión 3 se conserva, sin peso")
    func migracion() throws {
        let carpetaDelModelo = try #require(Bundle.main.url(forResource: "VARPOWER", withExtension: "momd"))
        let versionTres = try #require(NSManagedObjectModel(contentsOf: carpetaDelModelo.appending(path: "VARPOWER 3.mom")))
        let actual = try #require(NSManagedObjectModel(contentsOf: carpetaDelModelo))
        #expect(versionTres.entitiesByName["Video"]?.attributesByName["pesoKg"] == nil)
        #expect(actual.entitiesByName["Video"]?.attributesByName["pesoKg"] != nil)

        let carpeta = FileManager.default.temporaryDirectory.appending(path: "Migracion4-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let base = carpeta.appending(path: "base.sqlite")

        for entidad in versionTres.entities { entidad.managedObjectClassName = "NSManagedObject" }
        let viejo = NSPersistentStoreCoordinator(managedObjectModel: versionTres)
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
        _ = nuevoObjeto("Video", [
            "id": UUID(), "urlLocal": "video.mov", "fechaCaptura": Date(), "duracionSegundos": 12.0, "atleta": atleta
        ])
        try contextoViejo.save()
        try viejo.remove(almacenViejo)

        let nuevo = NSPersistentStoreCoordinator(managedObjectModel: actual)
        try nuevo.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: base, options: [
            NSMigratePersistentStoresAutomaticallyOption: true,
            NSInferMappingModelAutomaticallyOption: true
        ])
        let contextoNuevo = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        contextoNuevo.persistentStoreCoordinator = nuevo

        let pedido = NSFetchRequest<NSDictionary>(entityName: "Video")
        pedido.resultType = .dictionaryResultType
        let videos = try contextoNuevo.fetch(pedido)
        #expect(videos.count == 1)
        #expect(videos.first?["duracionSegundos"] as? Double == 12.0)
        #expect(videos.first?["pesoKg"] == nil)
    }
}

@Suite("Texto editable del peso")
struct TextoEditableDelPesoTests {
    @Test("El número se muestra sin la unidad, con coma decimal", arguments: [(80.0, "80"), (62.5, "62,5"), (100.25, "100,25")])
    func textoEditable(kilos: Double, esperado: String) {
        #expect(PesoDelLevantamiento.textoEditable(kilos) == esperado)
        #expect(PesoDelLevantamiento.interpretar(esperado) == kilos)
    }
}
