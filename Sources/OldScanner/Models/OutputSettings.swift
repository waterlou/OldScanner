import Foundation

enum OutputFormat: String, CaseIterable, Codable {
    case pdf
    case png
    case jpeg

    var displayName: String {
        rawValue.uppercased()
    }

    var fileExtension: String {
        self == .jpeg ? "jpg" : rawValue
    }
}

struct OutputSettings: Codable {
    var format: OutputFormat = .pdf
    var filenamePrefix: String = "Scan"
    var outputFolderPath: String?
    var jpegQuality: Double = 0.3

    mutating func ensureDefaultFolder() {
        guard outputFolderPath == nil else { return }
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        outputFolderPath = pictures?.appendingPathComponent("Scans").path
    }
}
