struct ScanSettings: Codable {
    var mode: ScanMode = .gray
    var resolution: Int = 300
    var duplex: Bool = false
    var autoBrightness: Bool = true
    var brightness: Int = 0
    var autoContrast: Bool = true
    var contrast: Int = 0
    var autoRemoveBlankBack: Bool = true
    var pageWidth: Double = 210.0
    var pageHeight: Double = 297.0
    var pollingEnabled: Bool = true
    var output = OutputSettings()

    private enum CodingKeys: String, CodingKey {
        case mode, resolution, duplex, autoBrightness, brightness
        case autoContrast, contrast, autoRemoveBlankBack
        case pageWidth, pageHeight, pollingEnabled, output
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(ScanMode.self, forKey: .mode) ?? .gray
        resolution = try c.decodeIfPresent(Int.self, forKey: .resolution) ?? 300
        duplex = try c.decodeIfPresent(Bool.self, forKey: .duplex) ?? false
        autoBrightness = try c.decodeIfPresent(Bool.self, forKey: .autoBrightness) ?? true
        brightness = try c.decodeIfPresent(Int.self, forKey: .brightness) ?? 0
        autoContrast = try c.decodeIfPresent(Bool.self, forKey: .autoContrast) ?? true
        contrast = try c.decodeIfPresent(Int.self, forKey: .contrast) ?? 0
        autoRemoveBlankBack = try c.decodeIfPresent(Bool.self, forKey: .autoRemoveBlankBack) ?? true
        pageWidth = try c.decodeIfPresent(Double.self, forKey: .pageWidth) ?? 210.0
        pageHeight = try c.decodeIfPresent(Double.self, forKey: .pageHeight) ?? 297.0
        pollingEnabled = try c.decodeIfPresent(Bool.self, forKey: .pollingEnabled) ?? true
        output = try c.decodeIfPresent(OutputSettings.self, forKey: .output) ?? OutputSettings()
    }

    static let availableResolutions = [100, 150, 200, 240, 300, 400, 600]

    var sourceOption: String {
        duplex ? "ADF Duplex" : "ADF Front"
    }
}
