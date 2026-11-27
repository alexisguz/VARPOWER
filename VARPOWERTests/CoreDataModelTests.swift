import Testing
import CoreData
@testable import VARPOWER

/// Tests del modelo Core Data completo (Intento, Video, Violaciones).
/// Verifica que la persistencia del resultado del motor de reglas funciona correctamente.
// viewContext pertenece al hilo principal: usarlo desde hilos de fondo (como hace Swift Testing
// por defecto) producía segfaults y "references outside of their own stores", visto en el CI.
// .serialized evita además que dos tests creen contenedores de Core Data al mismo tiempo.
@MainActor
@Suite("Tests del modelo Core Data", .serialized)
struct CoreDataModelTests {
    
    let controller: PersistenceController
    let context: NSManagedObjectContext
    
    init() {
        // Usar persistencia in-memory para tests (no guarda en disco)
        controller = PersistenceController(inMemory: true)
        context = controller.container.viewContext
    }
    
    @Test("Crear un atleta y persistirlo")
    func crearAtleta() throws {
        let entity = NSEntityDescription.entity(forEntityName: "Atleta", in: context)!
        let atleta = Atleta(entity: entity, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Juan"
        atleta.apellido = "Pérez"
        atleta.email = "juan@test.com"
        atleta.passwordHash = "hash123"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 75.0
        
        try context.save()
        
        // Verificar que se guardó
        let request = Atleta.fetchRequest()
        let atletas = try context.fetch(request)
        #expect(atletas.count == 1)
        #expect(atletas.first?.nombre == "Juan")
    }
    
    @Test("Crear un video asociado a un atleta")
    func crearVideo() throws {
        // 1. Crear atleta
        let entityAtleta = NSEntityDescription.entity(forEntityName: "Atleta", in: context)!
        let atleta = Atleta(entity: entityAtleta, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "María"
        atleta.apellido = "González"
        atleta.email = "maria@test.com"
        atleta.passwordHash = "hash456"
        atleta.sexo = true
        atleta.fechaNacimiento = Date()
        atleta.peso = 60.0
        
        // 2. Crear video
        let entityVideo = NSEntityDescription.entity(forEntityName: "Video", in: context)!
        let video = Video(entity: entityVideo, insertInto: context)
        video.id = UUID()
        video.fechaCaptura = Date()
        video.urlLocal = "/path/to/video.mp4"
        video.duracionSegundos = 10.5
        video.estaAnalizado = false
        video.atleta = atleta
        
        try context.save()
        
        // Verificar relación
        let request = Video.fetchRequest()
        let videos = try context.fetch(request)
        #expect(videos.count == 1)
        #expect(videos.first?.atleta.nombre == "María")
    }
    
    @Test("Crear un intento con violaciones usando el mapper")
    func crearIntentoConViolaciones() throws {
        // 1. Crear atleta y video
        let entityAtleta = NSEntityDescription.entity(forEntityName: "Atleta", in: context)!
        let atleta = Atleta(entity: entityAtleta, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Carlos"
        atleta.apellido = "López"
        atleta.email = "carlos@test.com"
        atleta.passwordHash = "hash789"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80.0
        
        let entityVideo = NSEntityDescription.entity(forEntityName: "Video", in: context)!
        let video = Video(entity: entityVideo, insertInto: context)
        video.id = UUID()
        video.fechaCaptura = Date()
        video.urlLocal = "/path/to/sentadilla.mp4"
        video.duracionSegundos = 8.0
        video.estaAnalizado = false
        video.atleta = atleta
        
        // 2. Simular resultado del motor de reglas
        let violaciones: [ViolacionRegla] = [
            .profundidadInsuficiente(deficit: 0.25),
            .reboteEnFondo
        ]
        
        let resultado = ResultadoValidacion(
            esValido: false,
            violaciones: violaciones,
            fotogramasDestacados: []
        )
        
        // 3. Usar el servicio para persistir
        let service = AnalisisService(context: context)
        try service.guardarAnalisis(resultado: resultado, video: video, tipo: .sentadilla)
        
        // 4. Verificar que se guardó correctamente
        let intentos = try service.obtenerIntentos(de: atleta)
        #expect(intentos.count == 1)
        #expect(intentos.first?.esValido == false)
        #expect(intentos.first?.tipoLevantamiento == "sentadilla")
        
        // 5. Verificar las violaciones
        let violacionesRecuperadas = service.obtenerViolaciones(de: intentos.first!)
        #expect(violacionesRecuperadas.count == 2)
        
        // 6. Verificar el mapper (dominio → Core Data → dominio)
        let primeraViolacion = violacionesRecuperadas.first { violacion in
            if case .profundidadInsuficiente = violacion {
                return true
            }
            return false
        }
        #expect(primeraViolacion != nil)
        
        if case .profundidadInsuficiente(let deficit) = primeraViolacion! {
            #expect(deficit == 0.25)
        }
    }
    
    @Test("Query SQL nativa: Intentos con profundidad insuficiente")
    func queryProfundidadInsuficiente() throws {
        // 1. Crear atleta y videos con diferentes tipos de violaciones
        let entityAtleta = NSEntityDescription.entity(forEntityName: "Atleta", in: context)!
        let atleta = Atleta(entity: entityAtleta, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Ana"
        atleta.apellido = "Martínez"
        atleta.email = "ana@test.com"
        atleta.passwordHash = "hash000"
        atleta.sexo = true
        atleta.fechaNacimiento = Date()
        atleta.peso = 65.0
        
        // Video 1: Con profundidad insuficiente
        let entityVideo1 = NSEntityDescription.entity(forEntityName: "Video", in: context)!
        let video1 = Video(entity: entityVideo1, insertInto: context)
        video1.id = UUID()
        video1.fechaCaptura = Date()
        video1.urlLocal = "/path/to/video1.mp4"
        video1.duracionSegundos = 8.0
        video1.estaAnalizado = false
        video1.atleta = atleta
        
        let service = AnalisisService(context: context)
        try service.guardarAnalisis(
            resultado: ResultadoValidacion(
                esValido: false,
                violaciones: [.profundidadInsuficiente(deficit: 0.20)],
                fotogramasDestacados: []
            ),
            video: video1,
            tipo: .sentadilla
        )
        
        // Video 2: Con rebote (no profundidad insuficiente)
        let entityVideo2 = NSEntityDescription.entity(forEntityName: "Video", in: context)!
        let video2 = Video(entity: entityVideo2, insertInto: context)
        video2.id = UUID()
        video2.fechaCaptura = Date()
        video2.urlLocal = "/path/to/video2.mp4"
        video2.duracionSegundos = 8.0
        video2.estaAnalizado = false
        video2.atleta = atleta
        
        try service.guardarAnalisis(
            resultado: ResultadoValidacion(
                esValido: false,
                violaciones: [.reboteEnFondo],
                fotogramasDestacados: []
            ),
            video: video2,
            tipo: .sentadilla
        )
        
        // 2. Query SQL nativa: solo los intentos con profundidad insuficiente
        let intentosProfundidad = try service.intentosConProfundidadInsuficiente(de: atleta)
        
        // 3. Verificar que solo devuelve 1 (el primero)
        #expect(intentosProfundidad.count == 1)
    }

    // MARK: - Métricas de las violaciones

    /// Crea un atleta con un video listo para analizar.
    private func crearVideo(email: String) -> (Atleta, Video) {
        let atleta = Atleta(entity: NSEntityDescription.entity(forEntityName: "Atleta", in: context)!, insertInto: context)
        atleta.id = UUID()
        atleta.nombre = "Test"
        atleta.apellido = "Atleta"
        atleta.email = email
        atleta.passwordHash = "hash"
        atleta.sexo = false
        atleta.fechaNacimiento = Date()
        atleta.peso = 80

        let video = Video(entity: NSEntityDescription.entity(forEntityName: "Video", in: context)!, insertInto: context)
        video.id = UUID()
        video.fechaCaptura = Date()
        video.urlLocal = "/path/to/video.mp4"
        video.duracionSegundos = 5
        video.estaAnalizado = false
        video.atleta = atleta
        return (atleta, video)
    }

    @Test("Los valores medidos de cada violación sobreviven al ciclo dominio → Core Data → dominio")
    func valoresDeViolacionesSePersisten() throws {
        let (atleta, video) = crearVideo(email: "metricas@test.com")
        let service = AnalisisService(context: context)

        let violaciones: [ViolacionRegla] = [
            .profundidadInsuficiente(deficit: 0.25),
            .gluteosDespegados(diferenciaAltura: 0.18),
            .sinPausaEnPecho(tiempoReal: 0.4),
            .bloqueoIncompleto(anguloDetectado: 153.0),
            .barraSoltada(alturaSobreLaCadera: 0.8)
        ]
        try service.guardarAnalisis(
            resultado: ResultadoValidacion(esValido: false, violaciones: violaciones, fotogramasDestacados: []),
            video: video,
            tipo: .sentadilla
        )

        let intento = try #require(try service.obtenerIntentos(de: atleta).first)
        let recuperadas = service.obtenerViolaciones(de: intento)

        #expect(recuperadas.count == violaciones.count)
        for esperada in violaciones {
            #expect(recuperadas.contains(esperada), "Falta \(esperada) en \(recuperadas)")
        }
    }

    @Test("Query estadística: déficit de profundidad promedio")
    func deficitPromedioEnProfundidadInsuficiente() throws {
        let (atleta, video1) = crearVideo(email: "promedio@test.com")
        let service = AnalisisService(context: context)

        try service.guardarAnalisis(
            resultado: ResultadoValidacion(esValido: false, violaciones: [.profundidadInsuficiente(deficit: 0.10)], fotogramasDestacados: []),
            video: video1,
            tipo: .sentadilla
        )

        let video2 = Video(entity: NSEntityDescription.entity(forEntityName: "Video", in: context)!, insertInto: context)
        video2.id = UUID()
        video2.fechaCaptura = Date()
        video2.urlLocal = "/path/to/video2.mp4"
        video2.duracionSegundos = 5
        video2.estaAnalizado = false
        video2.atleta = atleta
        try service.guardarAnalisis(
            resultado: ResultadoValidacion(esValido: false, violaciones: [.profundidadInsuficiente(deficit: 0.30)], fotogramasDestacados: []),
            video: video2,
            tipo: .sentadilla
        )

        let promedio = try #require(try service.deficitPromedioEnProfundidadInsuficiente(de: atleta))
        #expect(abs(promedio - 0.20) < 0.0001)
    }
}
