enum ScanMode: String, CaseIterable, Identifiable, Codable {
    case lineart = "Lineart"
    case gray = "Gray"
    case color = "Color"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lineart: "Lineart (B&W)"
        case .gray: "Grayscale"
        case .color: "Color"
        }
    }
}
