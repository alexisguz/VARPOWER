import Foundation

nonisolated struct FragmentoDeVideo: Equatable {
    let inicio: TimeInterval
    let fin: TimeInterval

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

    func limitar(_ tiempo: TimeInterval) -> TimeInterval {
        min(max(tiempo, inicio), fin)
    }

    func relativo(_ tiempo: TimeInterval) -> TimeInterval {
        limitar(tiempo) - inicio
    }
}
