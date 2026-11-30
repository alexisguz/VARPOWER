import Foundation

/// La parte del video que se muestra: el recorte con el que se hizo el análisis, o el video entero.
///
/// Por dentro, todos los instantes siguen contados desde el comienzo del video original (así coinciden con las
/// posiciones guardadas y con el reproductor). Al atleta se le muestran contados desde el comienzo del fragmento,
/// como si el recorte fuera un video aparte.
nonisolated struct FragmentoDeVideo: Equatable {
    let inicio: TimeInterval
    let fin: TimeInterval

    /// - Parameters:
    ///   - rango: El recorte; nil = todo el video. Se ajusta para que no se salga del video, y si no queda nada
    ///     utilizable se muestra el video entero.
    ///   - duracionDelVideo: 0 (todavía no se conoce) = no ajustar el final.
    init(rango: ClosedRange<TimeInterval>?, duracionDelVideo: TimeInterval) {
        let total = max(duracionDelVideo, 0)
        if let rango {
            let desde = max(rango.lowerBound, 0)
            let hasta = total > 0 ? min(rango.upperBound, total) : rango.upperBound
            if hasta > desde {
                inicio = desde
                fin = hasta
                return
            }
        }
        inicio = 0
        fin = total
    }

    var duracion: TimeInterval { fin - inicio }

    func contiene(_ tiempo: TimeInterval) -> Bool {
        tiempo >= inicio && tiempo <= fin
    }

    /// El instante más cercano que está dentro del fragmento.
    func limitar(_ tiempo: TimeInterval) -> TimeInterval {
        min(max(tiempo, inicio), fin)
    }

    /// El mismo instante, contado desde el comienzo del fragmento.
    func relativo(_ tiempo: TimeInterval) -> TimeInterval {
        limitar(tiempo) - inicio
    }
}
