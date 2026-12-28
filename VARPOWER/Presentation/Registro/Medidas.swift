import Foundation

nonisolated enum UnidadDePeso: String, CaseIterable, Identifiable {
    case kilos, libras

    var id: String { rawValue }
    var abreviatura: String { self == .kilos ? "kg" : "lb" }
    var nombre: String { self == .kilos ? "Kilos" : "Libras" }
}

nonisolated enum UnidadDeAltura: String, CaseIterable, Identifiable {
    case centimetros, piesYPulgadas

    var id: String { rawValue }
    var nombre: String { self == .centimetros ? "Centímetros" : "Pies y pulgadas" }
}

nonisolated enum Medidas {
    static let librasPorKilo = 2.2046226218
    static let centimetrosPorPulgada = 2.54

    static let rangoDePesoCorporalKg = 30.0...300.0
    static let rangoDeLevantamientoKg = 1.0...600.0
    static let rangoDeAlturaCm = 100...250
    static let edadMinima = 14

    static func kilos(desde valor: Double, en unidad: UnidadDePeso) -> Double {
        unidad == .kilos ? valor : valor / librasPorKilo
    }

    static func valor(desdeKilos kilos: Double, en unidad: UnidadDePeso) -> Double {
        unidad == .kilos ? kilos : kilos * librasPorKilo
    }

    static func centimetros(pies: Int, pulgadas: Int) -> Double {
        Double(pies * 12 + pulgadas) * centimetrosPorPulgada
    }

    static func piesYPulgadas(centimetros: Double) -> (pies: Int, pulgadas: Int) {
        let total = Int((centimetros / centimetrosPorPulgada).rounded())
        return (total / 12, total % 12)
    }

    static func numero(de texto: String) -> Double? {
        let limpio = texto.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !limpio.isEmpty, let valor = Double(limpio), valor.isFinite else { return nil }
        return valor
    }

    static func texto(de valor: Double) -> String {
        let redondeado = (valor * 10).rounded() / 10
        if redondeado == redondeado.rounded() { return String(Int(redondeado)) }
        return String(redondeado).replacingOccurrences(of: ".", with: ",")
    }

    static func edad(nacido fecha: Date, al hoy: Date = Date(), calendario: Calendar = .current) -> Int {
        calendario.dateComponents([.year], from: fecha, to: hoy).year ?? 0
    }
}
