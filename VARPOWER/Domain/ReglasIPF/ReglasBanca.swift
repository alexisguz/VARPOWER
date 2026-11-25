import Foundation
import CoreGraphics

// MARK: - HU-004: Validación de press de banca

func validarPressBanca(_ secuencia: [Fotograma]) -> ResultadoValidacion {
    let violaciones = [
        verificarGluteosEnBanco(secuencia),
        verificarPausaEnPecho(secuencia)
    ].compactMap { $0 }

    return ResultadoValidacion(esValido: violaciones.isEmpty, violaciones: violaciones, fotogramasDestacados: [])
}

// MARK: - Glúteos en el banco

/// Cuánto SUBIÓ la cadera respecto de su posición inicial, en escalas corporales (nil si no se puede medir).
///
/// Vision no detecta el banco como objeto, así que se aproxima comparando la cadera contra su propia posición
/// inicial (apoyada). Para que sea robusto a los errores de Vision:
///  - la posición inicial es la MEDIANA de los primeros cuadros, no un solo cuadro (que puede estar corrido);
///  - la curva se suaviza con una mediana corta (ignora los cuadros sueltos erróneos);
///  - solo cuenta la altura: levantar los glúteos es subir. Deslizarse a lo largo del banco no es una violación.
func medirSubidaDeLaCadera(
    _ secuencia: [Fotograma],
    ventanaDeSuavizado: TimeInterval = 0.2,
    ventanaInicial: TimeInterval = 0.4
) -> Double? {
    let escalas = secuencia.compactMap { escalaCorporal($0) }.filter { $0 > 0 }.sorted()
    guard !escalas.isEmpty else { return nil }
    let escala = escalas[escalas.count / 2]

    let muestras = secuencia.compactMap { fotograma in
        puntoBilateral(fotograma, izquierda: .caderaIzquierda, derecha: .caderaDerecha)
            .map { (tiempo: fotograma.timestamp, altura: Double($0.y) / escala) }
    }.sorted { $0.tiempo < $1.tiempo }
    guard muestras.count >= 2 else { return nil }

    let curva = suavizarConMediana(muestras.map(\.altura), tiempos: muestras.map(\.tiempo), ventana: ventanaDeSuavizado)
    let inicio = muestras[0].tiempo
    let iniciales = zip(muestras, curva).filter { $0.0.tiempo - inicio < ventanaInicial }.map(\.1).sorted()
    let base = iniciales.count % 2 == 1
        ? iniciales[iniciales.count / 2]
        : (iniciales[iniciales.count / 2 - 1] + iniciales[iniciales.count / 2]) / 2
    return max((curva.max() ?? base) - base, 0)
}

func verificarGluteosEnBanco(_ secuencia: [Fotograma]) -> ViolacionRegla? {
    guard let subida = medirSubidaDeLaCadera(secuencia) else { return .datosInsuficientes }
    return subida > umbralGluteosDespegados ? .gluteosDespegados(diferenciaAltura: subida) : nil
}

/// Cuánto puede subir la cadera, como fracción de la escala corporal, sin considerarse "despegada". A calibrar con video real.
private let umbralGluteosDespegados = 0.10

// MARK: - Pausa en el pecho

struct MedicionDePausa: Equatable {
    /// Segundos seguidos que la barra estuvo cerca de su punto más bajo.
    let duracion: TimeInterval
    let tiempoDelFondo: TimeInterval
    /// Cuánto bajó la barra, en escalas corporales.
    let recorrido: Double
}

/// Mide cuánto tiempo seguido la barra permanece en su punto más bajo (el pecho).
///
/// No hace falta saber DÓNDE está el pecho: es un tope mecánico, así que la barra se detiene en su propio
/// punto más bajo. (La versión anterior medía la distancia entre la barra y el punto medio de los hombros, que no
/// es el pecho: en un video real daba 0.5 escalas aun con la barra apoyada, y la regla no se podía cumplir nunca.)
/// La pausa es el lapso continuo en que la barra queda a menos del 5% de su recorrido sobre ese punto más bajo.
///
/// Ojo con la precisión: la barra frena al llegar al pecho, así que incluso al tocar y subir pasa unas décimas
/// de segundo dentro de esa banda (unos 0.3 s con una banda del 5%; con una del 10% eran 0.45 s y una pausa de
/// 0.4 s medía 0.85 s y pasaba como válida). Por eso la banda es chica y el mínimo exigido (0.75 s) queda entre
/// lo que mide un toque sin pausa (~0.3 s) y una pausa de 1 s (~1.3 s). Calibrado solo con curvas sintéticas:
/// falta un video real de banca donde se vean las muñecas durante todo el movimiento.
func medirPausaEnPecho(
    _ secuencia: [Fotograma],
    ventanaDeSuavizado: TimeInterval = 0.12,
    bandaDeContacto: Double = 0.05,
    recorridoMinimo: Double = 0.15,
    huecoMaximo: TimeInterval = 0.3
) -> MedicionDePausa? {
    let escalas = secuencia.compactMap { escalaCorporal($0) }.filter { $0 > 0 }.sorted()
    guard !escalas.isEmpty else { return nil }
    let escala = escalas[escalas.count / 2]

    let muestras = secuencia.compactMap { fotograma in
        puntoBarra(fotograma).map { (tiempo: fotograma.timestamp, altura: Double($0.y) / escala) }
    }.sorted { $0.tiempo < $1.tiempo }
    guard muestras.count >= 3 else { return nil }

    let tiempos = muestras.map(\.tiempo)
    let curva = suavizarConMediana(muestras.map(\.altura), tiempos: tiempos, ventana: ventanaDeSuavizado)
    guard let fondo = curva.indices.min(by: { curva[$0] < curva[$1] }), let techo = curva.max() else { return nil }

    let recorrido = techo - curva[fondo]
    // Si la barra casi no bajó nunca tocó el pecho: no hay pausa.
    guard recorrido >= recorridoMinimo else {
        return MedicionDePausa(duracion: 0, tiempoDelFondo: tiempos[fondo], recorrido: recorrido)
    }

    let umbral = curva[fondo] + bandaDeContacto * recorrido
    var izquierda = fondo
    while izquierda > 0, curva[izquierda - 1] <= umbral, tiempos[izquierda] - tiempos[izquierda - 1] <= huecoMaximo { izquierda -= 1 }
    var derecha = fondo
    while derecha < curva.count - 1, curva[derecha + 1] <= umbral, tiempos[derecha + 1] - tiempos[derecha] <= huecoMaximo { derecha += 1 }

    return MedicionDePausa(duracion: tiempos[derecha] - tiempos[izquierda], tiempoDelFondo: tiempos[fondo], recorrido: recorrido)
}

/// La barra tiene que quedarse quieta en el pecho un tiempo mínimo (0.75 s; a calibrar con el reglamento).
func verificarPausaEnPecho(_ secuencia: [Fotograma], duracionMinima: TimeInterval = 0.75) -> ViolacionRegla? {
    guard let medicion = medirPausaEnPecho(secuencia) else { return .datosInsuficientes }
    return medicion.duracion >= duracionMinima ? nil : .sinPausaEnPecho(tiempoReal: medicion.duracion)
}
