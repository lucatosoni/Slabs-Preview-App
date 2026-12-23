import Foundation

/// Errors of the inspection engine. Descriptions are user-facing (Italian).
public enum InspectionError: Error, LocalizedError, Equatable, Sendable {
    case ghostscriptNotFound(searched: [String])
    case ghostscriptFailed(status: Int32, message: String)
    case noSeparationsProduced
    case unreadablePlate(String)
    case inconsistentPlateSize(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .ghostscriptNotFound(let searched):
            "Ghostscript non trovato (cercato in: \(searched.joined(separator: ", "))). "
            + "Installalo dal Terminale con: brew install ghostscript"
        case .ghostscriptFailed(let status, let message):
            "Ghostscript è terminato con errore (codice \(status)).\n\(message)"
        case .noSeparationsProduced:
            "Ghostscript non ha prodotto alcuna lastra per questa pagina."
        case .unreadablePlate(let name):
            "Impossibile leggere la lastra \(name)."
        case .inconsistentPlateSize(let name):
            "La lastra \(name) ha dimensioni diverse dalle altre."
        case .cancelled:
            "Rendering annullato."
        }
    }
}
