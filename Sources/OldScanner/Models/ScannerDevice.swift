struct ScannerDevice: Identifiable, Hashable {
    let id: String
    let name: String
    let uri: String
    let vendor: String
    let model: String

    init(uri: String, name: String) {
        self.id = uri
        self.uri = uri
        self.name = name
        let parts = name.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        if parts.count >= 2 {
            vendor = parts[0]
            model = parts.dropFirst().joined(separator: " ")
        } else {
            vendor = ""
            model = name
        }
    }
}
